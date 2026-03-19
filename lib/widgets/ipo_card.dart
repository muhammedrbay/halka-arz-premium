import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import '../models/ipo_model.dart';
import '../screens/ipo_detail_screen.dart';
import '../services/realtime_price_service.dart';
import '../theme/app_colors.dart';

/// IPO listesi kart widget'ı — sade, profesyonel, beyaz arka plan
class IpoCard extends StatelessWidget {
  final IpoModel ipo;

  const IpoCard({super.key, required this.ipo});

  Color get _statusColor {
    switch (ipo.durum) {
      case 'taslak':
        return const Color(0xFFF59E0B); // amber
      case 'arz':
        return AppColors.lightBlue;
      case 'islem':
        return AppColors.deepBlue;
      default:
        return AppColors.textTertiary;
    }
  }

  String get _statusText {
    switch (ipo.durum) {
      case 'taslak':
        return 'Taslak';
      case 'arz':
        return 'Arz';
      case 'islem':
        return 'İşlem';
      default:
        return 'Bilinmiyor';
    }
  }

  PhosphorIconData get _statusIcon {
    switch (ipo.durum) {
      case 'taslak':
        return PhosphorIconsRegular.notepad;
      case 'arz':
        return PhosphorIconsRegular.handCoins;
      case 'islem':
        return PhosphorIconsRegular.chartLineUp;
      default:
        return PhosphorIconsRegular.question;
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => IpoDetailScreen(ipo: ipo)),
      ),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border, width: 1),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Üst satır: Şirket kodu + ad + durum badge
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.deepBlue,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      ipo.sirketKodu,
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      ipo.sirketAdi,
                      style: GoogleFonts.inter(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _statusColor.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: _statusColor.withOpacity(0.2),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PhosphorIcon(_statusIcon,
                            color: _statusColor, size: 12),
                        const SizedBox(width: 4),
                        Text(
                          _statusText,
                          style: GoogleFonts.inter(
                            color: _statusColor,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Orta: Fiyatlar
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Sol taraf: fiyat bilgileri
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _buildInfoChip(
                              PhosphorIconsRegular.currencyCircleDollar,
                              '₺${ipo.arzFiyati.toStringAsFixed(2)}',
                              'Arz Fiyatı',
                            ),
                            if (ipo.durum == 'islem' &&
                                RealtimePriceService.getPrice(
                                        ipo.sirketKodu) !=
                                    null) ...[
                              const SizedBox(width: 24),
                              _buildInfoChip(
                                PhosphorIconsRegular.chartLineUp,
                                '₺${RealtimePriceService.getPrice(ipo.sirketKodu)!.toStringAsFixed(2)}',
                                'Güncel Fiyat',
                                color: AppColors.lightBlue,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 12),
                        _buildInfoChip(
                          PhosphorIconsRegular.chartBar,
                          '${_formatNumber(ipo.toplamLot)} Lot',
                          'Toplam',
                        ),
                      ],
                    ),
                  ),
                  // Sağ taraf: Katılım rozeti
                  if (ipo.katilimEndeksineUygun) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.lightBlue.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                            color: AppColors.lightBlue.withOpacity(0.2)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PhosphorIcon(PhosphorIconsFill.sealCheck,
                              color: AppColors.lightBlue, size: 12),
                          const SizedBox(width: 4),
                          Text(
                            'Katılım',
                            style: GoogleFonts.inter(
                              color: AppColors.lightBlue,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),

              if (ipo.tarih.isNotEmpty) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    PhosphorIcon(PhosphorIconsRegular.calendarBlank,
                        color: AppColors.textTertiary, size: 12),
                    const SizedBox(width: 6),
                    Text(
                      ipo.tarih,
                      style: GoogleFonts.inter(
                        color: AppColors.textTertiary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoChip(
      PhosphorIconData icon, String value, String label,
      {Color? color}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            PhosphorIcon(icon,
                color: color ?? AppColors.textTertiary, size: 14),
            const SizedBox(width: 4),
            Text(
              value,
              style: GoogleFonts.inter(
                color: color ?? AppColors.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: GoogleFonts.inter(
              color: AppColors.textTertiary, fontSize: 10),
        ),
      ],
    );
  }

  String _formatNumber(int number) {
    if (number >= 1000000) {
      return '${(number / 1000000).toStringAsFixed(1)}M';
    }
    if (number >= 1000) {
      return '${(number / 1000).toStringAsFixed(0)}K';
    }
    return number.toString();
  }
}
