import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:story_view/story_view.dart';
import 'package:walkthrough1/brand.dart';
import 'package:walkthrough1/post_stats.dart';
import 'package:walkthrough1/skeleton.dart';
import 'package:walkthrough1/status_data.dart';

String _ago(DateTime? d) {
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'agora';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min';
  return '${diff.inHours} h';
}

/// Visualizador em tela cheia. Passa de pessoa em pessoa até o fim da lista.
class StatusViewerPage extends StatefulWidget {
  StatusViewerPage({
    Key? key,
    required this.groups,
    required this.initialIndex,
    required this.seen,
    required this.onSeen,
  }) : super(key: key);

  final List<StatusGroup> groups;
  final int initialIndex;

  /// Ids de status já vistos (compartilhado com a faixa da Home).
  final Set<String> seen;
  final ValueChanged<String> onSeen;

  @override
  _StatusViewerPageState createState() => _StatusViewerPageState();
}

class _StatusViewerPageState extends State<StatusViewerPage> {
  late int _groupIndex;

  @override
  void initState() {
    super.initState();
    _groupIndex = widget.initialIndex;
  }

  void _next() {
    if (_groupIndex + 1 < widget.groups.length) {
      setState(() => _groupIndex++);
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.groups[_groupIndex];
    return Scaffold(
      backgroundColor: Colors.black,
      body: _GroupViewer(
        key: ValueKey(group.authorId),
        group: group,
        seen: widget.seen,
        onSeen: widget.onSeen,
        onComplete: _next,
        onClose: () => Navigator.of(context).pop(),
      ),
    );
  }
}

class _GroupViewer extends StatefulWidget {
  _GroupViewer({
    Key? key,
    required this.group,
    required this.seen,
    required this.onSeen,
    required this.onComplete,
    required this.onClose,
  }) : super(key: key);

  final StatusGroup group;
  final Set<String> seen;
  final ValueChanged<String> onSeen;
  final VoidCallback onComplete;
  final VoidCallback onClose;

  @override
  _GroupViewerState createState() => _GroupViewerState();
}

class _GroupViewerState extends State<_GroupViewer> {
  final StoryController _controller = StoryController();

  late final List<StatusItem> _items;
  late final List<StoryItem> _storyItems;

  int _index = 0;
  String? _myReaction;
  int _viewCount = 0;

  bool get _isMe => widget.group.isMe;
  StatusItem get _current => _items[_index];

  @override
  void initState() {
    super.initState();

    // Começa no primeiro status ainda não visto (como WhatsApp/Instagram).
    final all = widget.group.items;
    final firstUnseen = all.indexWhere((i) => !widget.seen.contains(i.id));
    _items = (!_isMe && firstUnseen > 0) ? all.sublist(firstUnseen) : all;

    _storyItems = _items
        .map(
          (item) => StoryItem.pageImage(
            url: item.mediaUrl,
            controller: _controller,
            imageFit: BoxFit.contain,
            duration: Duration(seconds: 6),
          ),
        )
        .toList();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _onShow(int index) {
    if (index < 0 || index >= _items.length) return;
    _index = index;

    // O primeiro callback chega durante a construção: adia o setState.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _myReaction = null);
    });

    final id = _items[index].id;
    if (_isMe) {
      _loadViewCount(id);
    } else {
      _recordView(id);
      _loadMyReaction(id);
    }
  }

  void _recordView(String id) {
    if (widget.seen.contains(id)) return;
    widget.seen.add(id);
    widget.onSeen(id);
    markStatusViewed(id).catchError((_) {});
  }

  Future<void> _loadMyReaction(String id) async {
    try {
      final reaction = await fetchMyStatusReaction(id);
      if (mounted && _current.id == id) setState(() => _myReaction = reaction);
    } catch (_) {}
  }

  Future<void> _loadViewCount(String id) async {
    try {
      final viewers = await fetchStatusViewers(id);
      if (mounted && _current.id == id) {
        setState(() => _viewCount = viewers.length);
      }
    } catch (_) {}
  }

  Future<void> _react(String key) async {
    final id = _current.id;
    final previous = _myReaction;
    final next = previous == key ? null : key;

    setState(() => _myReaction = next);
    try {
      await setStatusReaction(id, next);
    } catch (_) {
      if (mounted && _current.id == id) setState(() => _myReaction = previous);
      _snack('Não foi possível reagir.');
    }
  }

  Future<void> _confirmDelete() async {
    _controller.pause();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Apagar este status?'),
        content: Text('Ele deixará de aparecer para todos.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('Apagar', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (ok != true) {
      if (mounted) _controller.play();
      return;
    }

    try {
      await deleteStatus(_current);
      statusRefresh.value++;
      if (mounted) widget.onClose();
    } catch (_) {
      _snack('Não foi possível apagar o status.');
      if (mounted) _controller.play();
    }
  }

  Future<void> _showViewers() async {
    _controller.pause();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ViewersSheet(statusId: _current.id),
    );
    if (mounted) _controller.play();
  }

  // --------------------------------------------------------------------- UI

  Widget _header() {
    final group = widget.group;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 48, 4, 0),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: Brand.lilac,
            backgroundImage: group.avatarUrl.isNotEmpty
                ? CachedNetworkImageProvider(group.avatarUrl)
                : null,
            child: group.avatarUrl.isEmpty
                ? Text(
                    group.name[0].toUpperCase(),
                    style: GoogleFonts.inter(
                        color: Brand.link, fontWeight: FontWeight.bold),
                  )
                : null,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isMe ? 'Seu status' : group.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold),
                ),
                Text(
                  _ago(_current.createdAt),
                  style: GoogleFonts.inter(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          if (_isMe)
            IconButton(
              tooltip: 'Apagar status',
              icon: Icon(Icons.delete_outline, color: Colors.white),
              onPressed: _confirmDelete,
            ),
          IconButton(
            tooltip: 'Fechar',
            icon: Icon(Icons.close, color: Colors.white),
            onPressed: widget.onClose,
          ),
        ],
      ),
    );
  }

  Widget _reactionBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Color(0x66000000),
        borderRadius: BorderRadius.circular(34),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: kReactions.map((r) {
          final selected = _myReaction == r[0];
          return GestureDetector(
            onTap: () => _react(r[0]),
            child: AnimatedContainer(
              duration: Duration(milliseconds: 150),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: selected ? Color(0x44FFFFFF) : Colors.transparent,
                shape: BoxShape.circle,
              ),
              child: Text(
                r[1],
                style: TextStyle(fontSize: selected ? 32 : 28),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _viewersButton() {
    return GestureDetector(
      onTap: _showViewers,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: Color(0x66000000),
          borderRadius: BorderRadius.circular(30),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.visibility, color: Colors.white, size: 20),
            SizedBox(width: 8),
            Text(
              _viewCount == 1 ? '1 visualização' : '$_viewCount visualizações',
              style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final caption = _current.caption;

    return Stack(
      children: [
        StoryView(
          storyItems: _storyItems,
          controller: _controller,
          onComplete: widget.onComplete,
          onStoryShow: (storyItem, index) => _onShow(index),
          onVerticalSwipeComplete: (direction) {
            if (direction == Direction.down) widget.onClose();
          },
          progressPosition: ProgressPosition.top,
          repeat: false,
        ),
        // Sombras para o texto ficar legível.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 150,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x99000000), Color(0x00000000)],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          height: 230,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Color(0xB3000000), Color(0x00000000)],
                ),
              ),
            ),
          ),
        ),
        Positioned(top: 0, left: 0, right: 0, child: _header()),
        if (caption.isNotEmpty)
          Positioned(
            left: 20,
            right: 20,
            bottom: 104,
            child: IgnorePointer(
              child: Text(
                caption,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                    color: Colors.white,
                    fontSize: 17,
                    height: 1.3,
                    fontWeight: FontWeight.w600),
              ),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 28,
          child: Center(child: _isMe ? _viewersButton() : _reactionBar()),
        ),
      ],
    );
  }
}

/// Lista de quem viu o status (só o dono vê).
class _ViewersSheet extends StatefulWidget {
  _ViewersSheet({required this.statusId});

  final String statusId;

  @override
  _ViewersSheetState createState() => _ViewersSheetState();
}

class _ViewersSheetState extends State<_ViewersSheet> {
  List<Map<String, dynamic>>? _viewers;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await fetchStatusViewers(widget.statusId);
      if (mounted) setState(() => _viewers = rows);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final viewers = _viewers;

    Widget body;
    if (_error) {
      body = Center(
        child: Text('Não foi possível carregar.',
            style: GoogleFonts.inter(color: Brand.inkSoft)),
      );
    } else if (viewers == null) {
      body = ViewersSkeleton();
    } else if (viewers.isEmpty) {
      body = Center(
        child: Text('Ninguém viu ainda.',
            style: GoogleFonts.inter(color: Brand.inkSoft, fontSize: 15)),
      );
    } else {
      body = ListView.builder(
        itemCount: viewers.length,
        itemBuilder: (context, i) {
          final v = viewers[i];
          final profile = v['profiles'];
          var username = '';
          var display = '';
          var avatar = '';
          if (profile is Map) {
            username = (profile['username'] ?? '').toString();
            display = (profile['display_name'] ?? '').toString();
            avatar = (profile['avatar_url'] ?? '').toString();
          }
          final name = display.isNotEmpty
              ? display
              : (username.isNotEmpty ? username : 'Usuário');
          final when = DateTime.tryParse((v['viewed_at'] ?? '').toString())?.toLocal();
          final reaction = (v['reaction'] ?? '').toString();

          return ListTile(
            leading: CircleAvatar(
              backgroundColor: Brand.lilac,
              backgroundImage:
                  avatar.isNotEmpty ? CachedNetworkImageProvider(avatar) : null,
              child: avatar.isEmpty
                  ? Text(name[0].toUpperCase(),
                      style: GoogleFonts.inter(
                          color: Brand.link, fontWeight: FontWeight.bold))
                  : null,
            ),
            title: Text(
              name,
              style: GoogleFonts.inter(
                  color: Brand.ink, fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              _ago(when),
              style: GoogleFonts.inter(color: Brand.inkSoft),
            ),
            trailing: reaction.isNotEmpty
                ? Text(reactionEmoji(reaction), style: TextStyle(fontSize: 26))
                : null,
          );
        },
      );
    }

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.6,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    viewers == null
                        ? 'Visualizações'
                        : (viewers.length == 1
                            ? '1 visualização'
                            : '${viewers.length} visualizações'),
                    style: GoogleFonts.inter(
                        color: Brand.ink,
                        fontSize: 18,
                        letterSpacing: 0,
                        fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close, color: Brand.ink),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Divider(height: 1),
          Expanded(child: body),
        ],
      ),
    );
  }
}
