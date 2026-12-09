import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:walkthrough1/app_cache.dart';
import 'package:walkthrough1/chat_service.dart';

/// Sheet estilo iOS com as configurações da conta (Sair / Excluir conta).
Future<void> showProfileSettingsSheet(BuildContext context) {
  final email = Supabase.instance.client.auth.currentUser?.email ?? '';

  return showCupertinoModalPopup<void>(
    context: context,
    builder: (sheetContext) => CupertinoActionSheet(
      title: Text('Configurações'),
      message: email.isNotEmpty ? Text(email) : null,
      actions: [
        CupertinoActionSheetAction(
          onPressed: () {
            Navigator.of(sheetContext).pop();
            _signOut(context);
          },
          child: Text('Sair'),
        ),
        CupertinoActionSheetAction(
          isDestructiveAction: true,
          onPressed: () {
            Navigator.of(sheetContext).pop();
            _confirmDelete(context);
          },
          child: Text('Excluir conta'),
        ),
      ],
      cancelButton: CupertinoActionSheetAction(
        onPressed: () => Navigator.of(sheetContext).pop(),
        child: Text('Cancelar'),
      ),
    ),
  );
}

Future<void> _signOut(BuildContext context) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  // Fecha telas empilhadas (ex.: perfil aberto a partir de Connections).
  navigator.popUntil((route) => route.isFirst);
  try {
    await Supabase.instance.client.auth.signOut();
  } catch (_) {}
  await AppCache.clear();
}

void _confirmDelete(BuildContext context) {
  showCupertinoDialog<void>(
    context: context,
    builder: (dialogContext) => CupertinoAlertDialog(
      title: Text('Excluir conta?'),
      content: Text(
        'Sua conta, suas postagens e suas fotos serão apagadas permanentemente. '
        'Esta ação não pode ser desfeita.',
      ),
      actions: [
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text('Cancelar'),
        ),
        CupertinoDialogAction(
          isDestructiveAction: true,
          onPressed: () {
            Navigator.of(dialogContext).pop();
            _deleteAccount(context);
          },
          child: Text('Excluir'),
        ),
      ],
    ),
  );
}

/// Apaga os arquivos do usuário no Storage (best effort).
Future<void> _removeFolder(SupabaseClient client, String bucket, String uid) async {
  try {
    for (var round = 0; round < 20; round++) {
      final files = await client.storage
          .from(bucket)
          .list(path: uid, searchOptions: SearchOptions(limit: 100));
      if (files.isEmpty) break;
      await client.storage
          .from(bucket)
          .remove(files.map((f) => '$uid/${f.name}').toList());
      if (files.length < 100) break;
    }
  } catch (_) {}
}

Future<void> _deleteAccount(BuildContext context) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final client = Supabase.instance.client;

  showCupertinoDialog<void>(
    context: navigator.context,
    barrierDismissible: false,
    builder: (_) => CupertinoAlertDialog(
      content: Padding(
        padding: const EdgeInsets.only(top: 8.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CupertinoActivityIndicator(),
            SizedBox(height: 12),
            Text('Excluindo conta...'),
          ],
        ),
      ),
    ),
  );

  try {
    final uid = client.auth.currentUser!.id;
    await _removeFolder(client, 'post-media', uid);
    await _removeFolder(client, 'avatars', uid);
    await _removeFolder(client, 'status-media', uid);
    await client.rpc('delete_my_account');
  } catch (_) {
    navigator.pop(); // fecha o "Excluindo conta..."
    showCupertinoDialog<void>(
      context: navigator.context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text('Não foi possível excluir'),
        content: Text('Tente novamente em instantes.'),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text('OK'),
          ),
        ],
      ),
    );
    return;
  }

  navigator.pop(); // fecha o "Excluindo conta..."
  navigator.popUntil((route) => route.isFirst);
  await ChatService.instance.wipeLocalData();
  await AppCache.clear();
  try {
    // A conta já não existe: só limpa a sessão local.
    await client.auth.signOut(scope: SignOutScope.local);
  } catch (_) {}
}
