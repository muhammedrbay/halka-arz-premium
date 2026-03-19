import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import '../models/portfolio_item.dart';
import '../services/portfolio_service.dart';
import '../theme/app_colors.dart';

/// Satış ekranı — Manuel satış fiyatı girişi ve net kar hesabı
class SellScreen extends StatefulWidget {
  final PortfolioItem item;

  const SellScreen({super.key, required this.item});

  @override
  State<SellScreen> createState() => _SellScreenState();
}

class _SellScreenState extends State<SellScreen> {
  final _fiyatController = TextEditingController();

  double get _satisFiyati =>
      double.tryParse(_fiyatController.text.replaceAll(',', '.')) ?? 0;

  double get _netKar {
    if (_satisFiyati <= 0) return 0;
    return (widget.item.toplamHisse * _satisFiyati) - widget.item.toplamMaliyet;
  }

  double get _netKarYuzde {
    if (widget.item.toplamMaliyet == 0) return 0;
    return (_netKar / widget.item.toplamMaliyet) * 100;
  }

  Future<void> _sat() async {
    if (_satisFiyati <= 0) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Satışı Onayla',
          style: GoogleFonts.inter(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          '${widget.item.sirketAdi} hisselerinizi '
          '₺${_satisFiyati.toStringAsFixed(2)} fiyattan satmak istediğinize emin misiniz?\n\n'
          'Net ${_netKar >= 0 ? "Kar" : "Zarar"}: '
          '₺${_netKar.abs().toStringAsFixed(2)}',
          style: GoogleFonts.inter(color: AppColors.textSecondary, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'İptal',
              style: GoogleFonts.inter(color: AppColors.textTertiary),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  _netKar >= 0 ? AppColors.profit : AppColors.loss,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              'Sat',
              style: GoogleFonts.inter(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final netKar = await PortfolioService.sellItem(
        widget.item.id,
        _satisFiyati,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Satış tamamlandı! Net ${netKar >= 0 ? "Kar" : "Zarar"}: '
              '₺${netKar.abs().toStringAsFixed(2)}',
              style: GoogleFonts.inter(fontWeight: FontWeight.w600),
            ),
            backgroundColor: AppColors.deepBlue,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );
        Navigator.pop(context, true);
      }
    }
  }

  @override
  void dispose() {
    _fiyatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        title: Text(
          'Hisse Sat',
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
            // Mevcut pozisyon bilgisi
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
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
                          item.sirketKodu,
                          style: GoogleFonts.inter(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          item.sirketAdi,
                          style: GoogleFonts.inter(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _buildRow('Alış Fiyatı',
                      '₺${item.arzFiyati.toStringAsFixed(2)}'),
                  _buildRow('Toplam Lot',
                      '${item.toplamLot} (${item.hesapSayisi} hesap × ${item.lotSayisi} lot)'),
                  _buildRow('Toplam Hisse', '${item.toplamHisse} adet'),
                  _buildRow('Toplam Maliyet',
                      '₺${item.toplamMaliyet.toStringAsFixed(2)}'),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Satış fiyatı girişi
            Text(
              'Satış Fiyatı',
              style: GoogleFonts.inter(
                color: AppColors.deepBlue,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Hisse başına satış fiyatını girin',
              style: GoogleFonts.inter(
                  color: AppColors.textTertiary, fontSize: 11),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _fiyatController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              style: GoogleFonts.inter(
                color: AppColors.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
              decoration: InputDecoration(
                hintText: '0.00',
                hintStyle: GoogleFonts.inter(
                  color: AppColors.textTertiary,
                  fontSize: 22,
                ),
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
                  borderSide: const BorderSide(
                      color: AppColors.deepBlue, width: 1.5),
                ),
                prefixIcon: Padding(
                  padding: const EdgeInsets.all(12),
                  child: PhosphorIcon(
                      PhosphorIconsRegular.currencyCircleDollar,
                      color: AppColors.deepBlue,
                      size: 22),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 18,
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),

            const SizedBox(height: 24),

            // Net kar/zarar gösterimi
            if (_satisFiyati > 0)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: (_netKar >= 0 ? AppColors.profit : AppColors.loss)
                      .withOpacity(0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color:
                        (_netKar >= 0 ? AppColors.profit : AppColors.loss)
                            .withOpacity(0.2),
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      _netKar >= 0 ? 'NET KAR' : 'NET ZARAR',
                      style: GoogleFonts.inter(
                        color: AppColors.textTertiary,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${_netKar >= 0 ? '+' : ''}₺${_netKar.toStringAsFixed(2)}',
                      style: GoogleFonts.inter(
                        color: _netKar >= 0
                            ? AppColors.profit
                            : AppColors.loss,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_netKarYuzde >= 0 ? '+' : ''}%${_netKarYuzde.toStringAsFixed(2)}',
                      style: GoogleFonts.inter(
                        color: (_netKar >= 0
                                ? AppColors.profit
                                : AppColors.loss)
                            .withOpacity(0.7),
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),

            const SizedBox(height: 30),

            // Sat butonu
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _satisFiyati > 0 ? _sat : null,
                icon: PhosphorIcon(PhosphorIconsRegular.tag,
                    color: Colors.white, size: 20),
                label: Text(
                  'Satışı Tamamla',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.deepBlue,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: AppColors.border,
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

  Widget _buildRow(String label, String value) {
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
          Flexible(
            child: Text(
              value,
              style: GoogleFonts.inter(
                color: AppColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }
}
