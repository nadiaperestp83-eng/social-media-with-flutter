import 'package:flutter/material.dart';
import 'package:walkthrough1/brand.dart';

/// Efeito shimmer (brilho que corre) para telas de carregamento.
/// Os filhos devem ser blocos brancos ([SkeletonBox]); o brilho pinta por cima.
class Shimmer extends StatefulWidget {
  Shimmer({Key? key, required this.child}) : super(key: key);

  final Widget child;

  @override
  _ShimmerState createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _controller.value;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (rect) => LinearGradient(
            begin: Alignment(-1.6 + 3.2 * t, -0.2),
            end: Alignment(-0.6 + 3.2 * t, 0.2),
            colors: [Color(0xFFE9EBEF), Color(0xFFF8F9FB), Color(0xFFE9EBEF)],
            stops: [0.0, 0.5, 1.0],
          ).createShader(rect),
          child: child,
        );
      },
    );
  }
}

/// Bloco do esqueleto (retângulo arredondado ou círculo).
class SkeletonBox extends StatelessWidget {
  SkeletonBox({
    Key? key,
    this.width,
    this.height = 14,
    this.radius = 8,
    this.circle = false,
  }) : super(key: key);

  final double? width;
  final double height;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: circle ? height : width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(radius),
      ),
    );
  }
}

/// Um post em carregamento.
class PostSkeleton extends StatelessWidget {
  PostSkeleton({Key? key, this.withImage = true}) : super(key: key);

  final bool withImage;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Brand.divider)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SkeletonBox(height: 44, circle: true),
              SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(width: 130, height: 14),
                  SizedBox(height: 8),
                  SkeletonBox(width: 90, height: 11),
                ],
              ),
            ],
          ),
          SizedBox(height: 14),
          SkeletonBox(height: 13),
          SizedBox(height: 8),
          SkeletonBox(width: 240, height: 13),
          if (withImage) ...[
            SizedBox(height: 14),
            SkeletonBox(height: 220, radius: 14),
          ],
          SizedBox(height: 14),
          Row(
            children: [
              SkeletonBox(width: 48, height: 20),
              SizedBox(width: 24),
              SkeletonBox(width: 48, height: 20),
              SizedBox(width: 24),
              SkeletonBox(width: 48, height: 20),
            ],
          ),
        ],
      ),
    );
  }
}

/// Feed em carregamento (3 posts).
class FeedSkeleton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: Column(
        children: [
          PostSkeleton(),
          PostSkeleton(withImage: false),
          PostSkeleton(),
        ],
      ),
    );
  }
}

/// Faixa de status em carregamento.
class StatusSkeleton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: ListView(
        scrollDirection: Axis.horizontal,
        physics: NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 25, 4, 0),
        children: List.generate(
          5,
          (i) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SkeletonBox(height: 71, circle: true),
                SizedBox(height: 10),
                SkeletonBox(width: 44, height: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Perfil em carregamento.
class ProfileSkeleton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: SingleChildScrollView(
        physics: NeverScrollableScrollPhysics(),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                SkeletonBox(height: 190, radius: 0),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: -56,
                  child: Center(child: SkeletonBox(height: 120, circle: true)),
                ),
              ],
            ),
            SizedBox(height: 72),
            SkeletonBox(width: 180, height: 24),
            SizedBox(height: 10),
            SkeletonBox(width: 110, height: 14),
            SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SkeletonBox(width: 90, height: 30, radius: 15),
                SizedBox(width: 8),
                SkeletonBox(width: 110, height: 30, radius: 15),
              ],
            ),
            SizedBox(height: 26),
            PostSkeleton(withImage: false),
            PostSkeleton(),
          ],
        ),
      ),
    );
  }
}

/// Comentários em carregamento.
class CommentsSkeleton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: Column(
        children: List.generate(
          4,
          (i) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(height: 36, circle: true),
                SizedBox(width: 8),
                Expanded(child: SkeletonBox(height: 56, radius: 16)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lista de visualizações em carregamento.
class ViewersSkeleton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: Column(
        children: List.generate(
          5,
          (i) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: [
                SkeletonBox(height: 40, circle: true),
                SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 120, height: 13),
                    SizedBox(height: 7),
                    SkeletonBox(width: 60, height: 10),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
