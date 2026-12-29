import 'package:flutter/material.dart';
import 'package:mechanix_camera/core/utils/app_colors.dart';

class BottomBar extends StatelessWidget {
  const BottomBar({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.bottomBarColor,
      padding: const EdgeInsets.only(left: 16, right: 16, bottom: 8, top: 8),
      child: Row(
        spacing: 2,
        children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back_sharp),
          ),
        ],
      ),
    );
  }
}
