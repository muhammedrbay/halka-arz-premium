import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import '../models/ipo_model.dart';
import '../models/portfolio_item.dart';
import '../services/portfolio_service.dart';
import '../theme/app_colors.dart';

/// Portföye halka arz ekleme ekranı — çoklu hesap desteği
class AddPortfolioScreen extends StatefulWidget {
  final IpoModel ipo;

  const AddPortfolioScreen({super.key, required this.ipo});

  @override
  State<AddPortfolioScreen> createState() => _AddPortfolioScreenState();
}

class _AddPortfolioScreenState extends State<AddPortfolioScreen> {
  final _lotController = TextEditingController(text: '1');
  final _hesapController = TextEditingController(text: '1');

  int get _lot => int.tryParse(_lotController.text) ?? 1;
  int get _hesap => int.tryParse(_hesapController.text) ?? 1;
  int get _toplamLot => _lot * _hesap;
  double get _toplamMaliyet => _toplamLot * widget.ipo.arzFiyati;

  @override
  void dispose() {
    _lotController.dispose();
    _hesapController.dispose();
    super.dispose();
  }

  Future<void> _ekle() async {
    final item = PortfolioItem(
      id: '${widget.ipo.sirketKodu}_${DateTime.now().millisecondsSinceEpoch}',
      sirketKodu: widget.ipo.sirketKodu,
      sirketAdi: widget.ipo.sirketAdi,
      arzFiyati: widget.ipo.arzFiyati,
      lotSayisi: _lot,
      hesapSayisi: _hesap,
      eklenmeTarihi: DateTime.now(),
    );

    await PortfolioService.addItem(item);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${widget.ipo.sirketAdi} portföye eklendi!',
            style: GoogleFonts.inter(fontWeight: FontWeight.w600),
          ),
          backgroundColor: AppColors.deepBlue,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      );
      Navigator.pop(context);
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        title: Text(
          'Portföye Ekle',
          style: GoogleFonts.inter(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        leading: IconButton(
          icon: PhosphorIcon(PhosphorIconsRegular.arrowLeft,
              color: AppColors.deepBlue),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Şirket bilgisi kartı
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.deepBlue.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      widget.ipo.sirketKodu,
                      style: GoogleFonts.inter(
                        color: AppColors.deepBlue,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.ipo.sirketAdi,
                          style: GoogleFonts.inter(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Arz Fiyatı: ₺${widget.ipo.arzFiyati.toStringAsFixed(2)}',
                          style: GoogleFonts.inter(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Hesap sayısı
            Text(
              'Kaç farklı hesaptan katıldınız?',
              style: GoogleFonts.inter(
                color: AppColors.deepBlue,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Toplam lot hesabında hesap sayısı × lot olarak hesaplanır',
              style: GoogleFonts.inter(
                  color: AppColors.textTertiary, fontSize: 11),
            ),
            const SizedBox(height: 10),
            _buildNumberInput(
              controller: _hesapController,
              icon: PhosphorIconsRegular.buildings,
              label: 'Hesap Sayısı',
              hint: 'Örn: 4',
            ),

            const SizedBox(height: 20),

            // Lot sayısı
            Text(
              'Her hesaptan aldığınız lot sayısı',
              style: GoogleFonts.inter(
                color: AppColors.textSecondary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            _buildNumberInput(
              controller: _lotController,
              icon: PhosphorIconsRegular.package,
              label: 'Lot Sayısı',
              hint: 'Örn: 1',
            ),

            const SizedBox(height: 24),

            // Özet kartı
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  _buildSummaryRow('Hesap Sayısı', '$_hesap adet'),
                  _buildSummaryRow('Lot / Hesap', '$_lot lot'),
                  Divider(color: AppColors.border, height: 24),
                  _buildSummaryRow('Toplam Lot', '$_toplamLot lot',
                      highlight: true),
                  _buildSummaryRow(
                    'Toplam Maliyet',
                    '₺${_toplamMaliyet.toStringAsFixed(2)}',
                    highlight: true,
                    color: AppColors.lightBlue,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 30),

            // Ekle butonu
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _ekle,
                icon: PhosphorIcon(PhosphorIconsRegular.checkCircle,
                    color: Colors.white, size: 20),
                label: Text(
                  'Portföye Ekle',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.deepBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNumberInput({
    required TextEditingController controller,
    required PhosphorIconData icon,
    required String label,
    required String hint,
  }) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      style: GoogleFonts.inter(
        color: AppColors.textPrimary,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.inter(color: AppColors.textTertiary),
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide:
              const BorderSide(color: AppColors.deepBlue, width: 1.5),
        ),
        prefixIcon: Padding(
          padding: const EdgeInsets.all(12),
          child: PhosphorIcon(icon, color: AppColors.deepBlue, size: 22),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
      onChanged: (_) => setState(() {}),
    );
  }

  Widget _buildSummaryRow(
    String label,
    String value, {
    bool highlight = false,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
                color: AppColors.textSecondary, fontSize: 13),
          ),
          Text(
            value,
            style: GoogleFonts.inter(
              color: color ??
                  (highlight
                      ? AppColors.textPrimary
                      : AppColors.textSecondary),
              fontSize: highlight ? 15 : 13,
              fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
