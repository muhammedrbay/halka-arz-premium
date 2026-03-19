import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import '../theme/app_colors.dart';

/// Büyük, belirgin Katılım Endeksi filtre toggle switch'i
class KatilimToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const KatilimToggle({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: value
            ? AppColors.lightBlue.withOpacity(0.06)
            : AppColors.surface,
        border: Border.all(
          color: value
              ? AppColors.lightBlue.withOpacity(0.3)
              : AppColors.border,
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: value
                  ? AppColors.lightBlue.withOpacity(0.1)
                  : AppColors.surfaceSecondary,
            ),
            child: PhosphorIcon(
              PhosphorIconsFill.sealCheck,
              color: value ? AppColors.lightBlue : AppColors.textTertiary,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Katılım Endeksine Uygun',
                  style: GoogleFonts.inter(
                    color: value
                        ? AppColors.lightBlue
                        : AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value
                      ? 'Sadece uygun olanlar gösteriliyor'
                      : 'Tüm halka arzlar gösteriliyor',
                  style: GoogleFonts.inter(
                    color: AppColors.textTertiary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          Transform.scale(
            scale: 1.1,
            child: Switch(
              value: value,
              onChanged: onChanged,
              activeColor: AppColors.lightBlue,
              activeTrackColor: AppColors.lightBlue.withOpacity(0.3),
              inactiveThumbColor: AppColors.textTertiary,
              inactiveTrackColor: AppColors.border,
            ),
          ),
        ],
      ),
    );
  }
}
