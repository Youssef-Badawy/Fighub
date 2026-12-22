import 'package:flutter/material.dart';

/// Shared high-resolution T-Shirt Art brand mark.
/// The PNG is generated at 1024x1024 by scripts/extract_logo.py.
class TShirtArtLogo {
  static Widget image({
    double? width,
    double? height,
    BoxFit fit = BoxFit.contain,
  }) {
    return Image.asset(
      'assets/tshirt_art_logo.png',
      width: width,
      height: height,
      fit: fit,
      filterQuality: FilterQuality.high,
      errorBuilder: (_, __, ___) => const Icon(
        Icons.palette_rounded,
        color: Color(0xFF5146E5),
      ),
    );
  }
}
