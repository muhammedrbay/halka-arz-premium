import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import '../models/ipo_model.dart';
import '../theme/app_colors.dart';
import 'add_portfolio_screen.dart';

/// IPO Detay Sayfası — sade, profesyonel, beyaz arka plan
class IpoDetailScreen extends StatefulWidget {
  final IpoModel ipo;

  const IpoDetailScreen({super.key, required this.ipo});

  @override
  State<IpoDetailScreen> createState() => _IpoDetailScreenState();
}

class _IpoDetailScreenState extends State<IpoDetailScreen> {
  final _katilimciController = TextEditingController();
  double _tahminiLot = 0;
  double _tahminiTutar = 0;

  void _hesapla() {
    final katilimci = int.tryParse(_katilimciController.text) ?? 0;
    setState(() {
      _tahminiLot = widget.ipo.tahminiLot(katilimci);
      _tahminiTutar = _tahminiLot * widget.ipo.arzFiyati * 1000;
    });
  }

  @override
  void dispose() {
    _katilimciController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ipo = widget.ipo;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        slivers: [
          // AppBar
          SliverAppBar(
            expandedHeight: 120,
            pinned: true,
            backgroundColor: AppColors.background,
            surfaceTintColor: AppColors.background,
            leading: IconButton(
              icon: PhosphorIcon(
                PhosphorIconsRegular.arrowLeft,
                color: AppColors.deepBlue,
              ),
              onPressed: () => Navigator.pop(context),
            ),
            flexibleSpace: FlexibleSpaceBar(
              title: Text(
                ipo.sirketKodu,
                style: GoogleFonts.inter(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                  color: AppColors.textPrimary,
                ),
              ),
              background: Container(
                color: AppColors.background,
              ),
            ),
          ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Şirket Bilgileri
                  _buildSectionTitle('Şirket Bilgileri'),
                  const SizedBox(height: 12),
                  _buildInfoCard([
                    _buildInfoRow('Şirket Adı', ipo.sirketAdi),
                    _buildInfoRow(
                        'Arz Fiyatı', '₺${ipo.arzFiyati.toStringAsFixed(2)}'),
                    _buildInfoRow(
                        'Toplam Lot', '${_formatNumber(ipo.toplamLot)} Lot'),
                    _buildInfoRow('Dağıtım Şekli', ipo.dagitimSekli),
                    _buildInfoRow('Konsorsiyum Lideri', ipo.konsorsiyumLideri),
                    _buildInfoRow(
                        'Pazar', ipo.pazar.isEmpty ? 'Belirtilmedi' : ipo.pazar),
                    _buildInfoRow('Katılım Endeksine Uygun',
                        ipo.katilimEndeksineUygun ? 'Evet' : 'Hayır'),
                  ]),

                  const SizedBox(height: 20),

                  // Tarihler
                  _buildSectionTitle('Tarihler'),
                  const SizedBox(height: 12),
                  _buildInfoCard([
                    _buildInfoRow('Halka Arz Tarihi',
                        ipo.tarih.isEmpty ? 'Belirtilmedi' : ipo.tarih),
                    _buildInfoRow(
                      'Bist İlk İşlem',
                      ipo.bistIlkIslemTarihi.isEmpty
                          ? 'Belirtilmedi'
                          : ipo.bistIlkIslemTarihi,
                    ),
                    if (ipo.durum == 'islem' && ipo.sonFiyat != null)
                      _buildInfoRow('Son Fiyat', ipo.sonFiyatFormatli),
                  ]),

                  const SizedBox(height: 20),

                  // Fon Kullanım Yeri
                  if (ipo.fonKullanimYeri.isNotEmpty) ...[
                    _buildSectionTitle('Fon Kullanım Yeri'),
                    const SizedBox(height: 12),
                    _buildFonKullanimCard(ipo.fonKullanimYeri),
                    const SizedBox(height: 20),
                  ],

                  // Şirket Açıklaması
                  if (ipo.durum == 'islem' &&
                      ipo.sirketAciklama.isNotEmpty) ...[
                    _buildSectionTitle('Şirket Açıklaması'),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text(
                        ipo.sirketAciklama,
                        style: GoogleFonts.inter(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                          height: 1.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Tahmini Lot Hesaplayıcı
                  _buildSectionTitle('Tahmini Lot Hesaplayıcı'),
                  const SizedBox(height: 12),
                  _buildCalculatorCard(ipo),

                  const SizedBox(height: 24),

                  // Portföye Ekle butonu
                  _buildAddToPortfolioButton(ipo),

                  const SizedBox(height: 24),

                  // Yasal Uyarı
                  Center(
                    child: Text(
                      'Piyasa kuralları gereği veriler 15-20 dakika gecikmeli sağlanmaktadır.',
                      style: GoogleFonts.inter(
                        color: AppColors.textTertiary,
                        fontSize: 11,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),

                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title.toUpperCase(),
      style: GoogleFonts.inter(
        color: AppColors.textTertiary,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
      ),
    );
  }

  Widget _buildInfoCard(List<Widget> children) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(children: children),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(color: AppColors.textSecondary, fontSize: 13),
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

  Widget _buildCalculatorCard(IpoModel ipo) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tahmini Katılımcı Sayısı',
            style: GoogleFonts.inter(
              color: AppColors.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _katilimciController,
                  keyboardType: TextInputType.number,
                  style: GoogleFonts.inter(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Örn: 150000',
                    hintStyle: GoogleFonts.inter(
                      color: AppColors.textTertiary,
                      fontSize: 14,
                    ),
                    filled: true,
                    fillColor: AppColors.background,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                          color: AppColors.deepBlue, width: 1.5),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    prefixIcon: Padding(
                      padding: const EdgeInsets.all(12),
                      child: PhosphorIcon(PhosphorIconsRegular.users,
                          color: AppColors.deepBlue, size: 20),
                    ),
                  ),
                  onChanged: (_) => _hesapla(),
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                onPressed: _hesapla,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.deepBlue,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: Text(
                  'Hesapla',
                  style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),

          // Sonuçlar
          if (_tahminiLot > 0) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.deepBlue.withOpacity(0.04),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppColors.deepBlue.withOpacity(0.1),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          'Tahmini Lot',
                          style: GoogleFonts.inter(
                              color: AppColors.textSecondary, fontSize: 11),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _tahminiLot.toStringAsFixed(2),
                          style: GoogleFonts.inter(
                            color: AppColors.deepBlue,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                      width: 1, height: 40, color: AppColors.border),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          'Gerekli Tutar',
                          style: GoogleFonts.inter(
                              color: AppColors.textSecondary, fontSize: 11),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '₺${_formatCurrency(_tahminiTutar)}',
                          style: GoogleFonts.inter(
                            color: AppColors.lightBlue,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Kişi Başı Lot
          if (ipo.kisiBashiLot.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  PhosphorIcon(PhosphorIconsRegular.user,
                      color: AppColors.deepBlue, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    'Kişi Başı Lot: ',
                    style: GoogleFonts.inter(
                      color: AppColors.deepBlue,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    ipo.kisiBashiLot,
                    style: GoogleFonts.inter(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAddToPortfolioButton(IpoModel ipo) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => AddPortfolioScreen(ipo: ipo)),
          );
        },
        icon: PhosphorIcon(PhosphorIconsRegular.plusCircle,
            color: Colors.white, size: 20),
        label: Text(
          'Portföye Ekle',
          style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 15),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.deepBlue,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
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

  String _formatCurrency(double amount) {
    if (amount >= 1000000) {
      return '${(amount / 1000000).toStringAsFixed(2)}M';
    }
    if (amount >= 1000) {
      return '${(amount / 1000).toStringAsFixed(1)}K';
    }
    return amount.toStringAsFixed(2);
  }

  // ── Fon Kullanım Yeri — renkli bar + legend ───────────────────
  static const _fonColors = [
    AppColors.deepBlue,
    AppColors.lightBlue,
    Color(0xFF64748B), // slate
    Color(0xFF94A3B8), // lighter slate
    Color(0xFF334155), // darker
    Color(0xFF475569),
    Color(0xFF1E293B),
    Color(0xFF0F172A),
  ];

  Widget _buildFonKullanimCard(List<Map<String, dynamic>> items) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Renkli bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              child: Row(
                children: [
                  for (int i = 0; i < items.length; i++)
                    Expanded(
                      flex:
                          ((items[i]['yuzde'] as int?) ?? 0).clamp(1, 100),
                      child: Container(
                          color: _fonColors[i % _fonColors.length]),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          // Legend rows
          for (int i = 0; i < items.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _fonColors[i % _fonColors.length],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      items[i]['aciklama'] ?? '',
                      style: GoogleFonts.inter(
                          color: AppColors.textSecondary, fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    items[i]['gorunen_yuzde'] ??
                        '%${items[i]['yuzde'] ?? 0}',
                    style: GoogleFonts.inter(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
