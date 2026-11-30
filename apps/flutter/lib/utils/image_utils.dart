import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Choisit la bonne résolution TMDB selon la largeur de l'écran
/// (image "original" sur les grands écrans / écrans larges).
String adaptImageUrl(String url, double screenWidth) {
  if (!url.contains('image.tmdb.org/t/p/')) return url;
  // 'original' pèse souvent 3 à 10 Mo : trop lent. w1280 suffit sous le dégradé.
  final size = screenWidth > 1000 ? 'w1280' : 'w780';
  return url.replaceFirst(RegExp(r'/t/p/(w\d+|original)/'), '/t/p/$size/');
}

/// Largeur des affiches dans les lignes, selon la taille de l'écran.
double rowPosterWidth(BuildContext context) {
  final w = MediaQuery.of(context).size.width;
  if (w >= 2800) return 200;
  if (w >= 1900) return 170;
  return 145;
}

/// Image de fond qui s'adapte à tous les écrans, y compris les écrans
/// ultra-larges (21:9, 32:9) : au lieu d'étirer et de couper l'image 16:9,
/// elle est placée à droite et se fond dans le noir sur la gauche.
class AdaptiveBackdrop extends StatelessWidget {
  final String url;
  final Color fadeColor;

  /// Position verticale de l'image (-1 = haut, 0 = centre).
  final double verticalAlign;

  const AdaptiveBackdrop({
    super.key,
    required this.url,
    this.fadeColor = Colors.black,
    this.verticalAlign = -0.4,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth.isFinite ? c.maxWidth : screenWidth;
        final h = c.maxHeight.isFinite ? c.maxHeight : w / 1.78;
        final image = CachedNetworkImage(
          imageUrl: adaptImageUrl(url, screenWidth),
          fit: BoxFit.cover,
          alignment: Alignment(0, verticalAlign),
          fadeInDuration: const Duration(milliseconds: 250),
          errorWidget: (_, __, ___) => ColoredBox(color: fadeColor),
        );

        // Écran "normal" : l'image remplit tout.
        if (w / h <= 2.0) return image;

        // Écran ultra-large : image en 16:9 à droite, fondu vers la gauche.
        final imgW = (h * 16 / 9).clamp(0.0, w);
        final start = ((w - imgW) / w).clamp(0.0, 1.0);
        final end = (start + 0.25 * imgW / w).clamp(0.0, 1.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: fadeColor),
            Positioned(right: 0, top: 0, bottom: 0, width: imgW, child: image),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [fadeColor, fadeColor, fadeColor.withOpacity(0)],
                  stops: [0.0, start, end],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
