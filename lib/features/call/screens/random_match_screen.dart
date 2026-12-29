import 'package:flutter/material.dart';
import '../../discovery/widgets/random_match_spotlight_view.dart';

/// Standalone wrapper for the full-screen Random Match Spotlight experience.
class RandomMatchScreen extends StatelessWidget {
  const RandomMatchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF090420),
      body: SafeArea(
        child: RandomMatchSpotlightView(
          onExit: () => Navigator.pop(context),
        ),
      ),
    );
  }
}
