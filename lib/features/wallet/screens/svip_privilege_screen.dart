import 'package:flutter/material.dart';
import '../../rank/screens/svip_membership_screen.dart';

/// Delegates to the full dynamic SVIP0-SVIP8 Membership System screen.
class SvipPrivilegeScreen extends StatelessWidget {
  final int initialLevelIndex;

  const SvipPrivilegeScreen({
    super.key,
    this.initialLevelIndex = 1,
  });

  @override
  Widget build(BuildContext context) {
    return const SvipMembershipScreen();
  }
}
