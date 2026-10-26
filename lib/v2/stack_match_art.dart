import 'package:flutter/material.dart';

/// The animal sheet was illustrated as stickers rather than an exact grid.
/// These source bounds follow the complete silhouettes with a small transparent
/// margin. Equal thirds of the sheet would include ears/tails from another row.
class StackMatchAnimalArt extends StatelessWidget {
  final int kind;
  const StackMatchAnimalArt({super.key, required this.kind});

  static const sourceSize = Size(1448, 1086);
  static const sourceRects = <Rect>[
    Rect.fromLTRB(25, 54, 353, 375), // Fox.
    Rect.fromLTRB(30, 417, 348, 707), // Panda.
    Rect.fromLTRB(760, 30, 1048, 378), // Rabbit, including the ears.
    Rect.fromLTRB(394, 72, 702, 370), // Cat.
    Rect.fromLTRB(1115, 727, 1403, 1029), // Duck.
    Rect.fromLTRB(741, 448, 1058, 702), // Frog.
    Rect.fromLTRB(1095, 407, 1424, 714), // Owl.
    Rect.fromLTRB(712, 736, 1099, 1035), // Dog.
    Rect.fromLTRB(1098, 85, 1419, 377), // Bear.
  ];

  @override
  Widget build(BuildContext context) {
    final source = sourceRects[kind];
    return Center(
      child: AspectRatio(
        aspectRatio: source.width / source.height,
        child: LayoutBuilder(
          builder: (context, box) {
            final scale = box.maxWidth / source.width;
            final image = Stack(
              children: [
                Positioned(
                  left: -source.left * scale,
                  top: -source.top * scale,
                  width: sourceSize.width * scale,
                  height: sourceSize.height * scale,
                  child: Image.asset(
                    'assets/images/stitch/animals.png',
                    fit: BoxFit.fill,
                    filterQuality: FilterQuality.medium,
                    excludeFromSemantics: true,
                  ),
                ),
              ],
            );
            // The pig to the dog's left reaches into the otherwise transparent
            // upper-left corner of its bounding box. Keep that neighbour out;
            // the dog's own silhouette does not enter this small corner.
            if (kind == 7) {
              return ClipPath(clipper: _DogCornerClipper(scale), child: image);
            }
            return ClipRect(child: image);
          },
        ),
      ),
    );
  }
}

class _DogCornerClipper extends CustomClipper<Path> {
  final double scale;
  const _DogCornerClipper(this.scale);
  @override
  Path getClip(Size size) => Path()
    ..moveTo(16 * scale, 0)
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height)
    ..lineTo(0, size.height)
    ..lineTo(0, 90 * scale)
    ..lineTo(16 * scale, 90 * scale)
    ..close();
  @override
  bool shouldReclip(_DogCornerClipper oldClipper) => scale != oldClipper.scale;
}
