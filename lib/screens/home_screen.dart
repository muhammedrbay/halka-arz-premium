import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import '../models/ipo_model.dart';
import '../services/ipo_service.dart';
import '../widgets/ipo_card.dart';
import '../widgets/katilim_toggle.dart';
import '../services/realtime_price_service.dart';
import '../services/ad_service.dart';
import '../theme/app_colors.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

enum _SortType { tarihYeni, tarihEski, fiyatArtan, fiyatAzalan, isimAZ, isimZA }

/// Ana Ekran — 3 sekmeli halka arz listesi
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<IpoModel> _allIpos = [];
  bool _katilimFilter = false;
  bool _isLoading = true;
  _SortType _sortType = _SortType.tarihYeni;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  Future<void> _loadData() async {
    final cached = await IpoService.getIpos();
    if (cached.isNotEmpty && mounted) {
      setState(() {
        _allIpos = cached;
        _isLoading = false;
      });
    }
    try {
      await RealtimePriceService.fetchAll();
      if (mounted) setState(() {});
    } catch (_) {}
    if (_isLoading && mounted) {
      setState(() => _isLoading = false);
    }
  }

  List<IpoModel> _getFilteredIpos(String durum) {
    var filtered = IpoService.filterByDurum(_allIpos, durum);
    if (_katilimFilter) {
      filtered = IpoService.filterKatilimEndeksi(filtered);
    }
    filtered = List.from(filtered);
    switch (_sortType) {
      case _SortType.tarihYeni:
        filtered.sort((a, b) => _getSortDate(b).compareTo(_getSortDate(a)));
        break;
      case _SortType.tarihEski:
        filtered.sort((a, b) => _getSortDate(a).compareTo(_getSortDate(b)));
        break;
      case _SortType.fiyatArtan:
        filtered.sort((a, b) => a.arzFiyati.compareTo(b.arzFiyati));
        break;
      case _SortType.fiyatAzalan:
        filtered.sort((a, b) => b.arzFiyati.compareTo(a.arzFiyati));
        break;
      case _SortType.isimAZ:
        filtered.sort((a, b) => a.sirketAdi.compareTo(b.sirketAdi));
        break;
      case _SortType.isimZA:
        filtered.sort((a, b) => b.sirketAdi.compareTo(a.sirketAdi));
        break;
    }
    return filtered;
  }

  static const _ayMap = {
    'ocak': 1, 'şubat': 2, 'mart': 3, 'nisan': 4,
    'mayıs': 5, 'haziran': 6, 'temmuz': 7, 'ağustos': 8,
    'eylül': 9, 'ekim': 10, 'kasım': 11, 'aralık': 12,
  };

  DateTime _parseDate(String s) {
    if (s.isEmpty) return DateTime(2000);
    try {
      if (s.contains('.')) {
        final part = s.split(' - ').last.trim().split(' ').first.trim();
        final parts = part.split('.');
        if (parts.length == 3) {
          return DateTime(int.parse(parts[2]), int.parse(parts[1]), int.parse(parts[0]));
        }
      }
      final iso = DateTime.tryParse(s);
      if (iso != null) return iso;
      final tokens = s.replaceAll(RegExp(r'\(.*?\)'), '').trim().split(RegExp(r'\s+'));
      if (tokens.length >= 3) {
        final yil = int.tryParse(tokens.last);
        final ayStr = tokens[tokens.length - 2].toLowerCase();
        final ay = _ayMap[ayStr];
        if (yil != null && ay != null) {
          final gunler = tokens[0].split('-').map((g) => int.tryParse(g) ?? 0).toList();
          final sonGun = gunler.reduce((a, b) => a > b ? a : b);
          if (sonGun > 0) return DateTime(yil, ay, sonGun);
        }
      }
    } catch (_) {}
    return DateTime(2000);
  }

  DateTime _getSortDate(IpoModel ipo) {
    if (ipo.tarih.isNotEmpty) return _parseDate(ipo.tarih);
    if (ipo.bistIlkIslemTarihi.isNotEmpty) return _parseDate(ipo.bistIlkIslemTarihi);
    if (ipo.guncellemeZamani.isNotEmpty) return _parseDate(ipo.guncellemeZamani);
    return DateTime(2000);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.background,
      child: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            KatilimToggle(
              value: _katilimFilter,
              onChanged: (val) => setState(() => _katilimFilter = val),
            ),
            _buildTabBar(),
            Expanded(
              child: _isLoading
                  ? Center(
                      child: CircularProgressIndicator(
                        color: AppColors.deepBlue,
                      ),
                    )
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _buildIpoList('taslak'),
                        _buildIpoList('arz'),
                        _buildIpoList('islem', showSort: true),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.deepBlue,
              borderRadius: BorderRadius.circular(12),
            ),
            child: PhosphorIcon(
              PhosphorIconsRegular.chartLineUp,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Halka Arz Takip',
                style: GoogleFonts.inter(
                  color: AppColors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Güncel halka arzları keşfet',
                style: GoogleFonts.inter(
                    color: AppColors.textTertiary, fontSize: 12),
              ),
            ],
          ),
          const Spacer(),
          IconButton(
            onPressed: _loadData,
            icon: PhosphorIcon(PhosphorIconsRegular.arrowsClockwise,
                color: AppColors.deepBlue),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceSecondary,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: TabBar(
        controller: _tabController,
        indicator: BoxDecoration(
          color: AppColors.deepBlue,
          borderRadius: BorderRadius.circular(10),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelColor: Colors.white,
        unselectedLabelColor: AppColors.textSecondary,
        labelStyle: GoogleFonts.inter(
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
        tabs: [
          Tab(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                PhosphorIcon(PhosphorIconsRegular.notepad,
                    size: 16, color: Colors.white),
                const SizedBox(width: 4),
                Text('Taslak', style: GoogleFonts.inter(fontSize: 12)),
              ],
            ),
          ),
          Tab(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                PhosphorIcon(PhosphorIconsRegular.handCoins,
                    size: 16, color: Colors.white),
                const SizedBox(width: 4),
                Text('Arz', style: GoogleFonts.inter(fontSize: 12)),
              ],
            ),
          ),
          Tab(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                PhosphorIcon(PhosphorIconsRegular.chartLineUp,
                    size: 16, color: Colors.white),
                const SizedBox(width: 4),
                Text('İşlem', style: GoogleFonts.inter(fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIpoList(String durum, {bool showSort = false}) {
    final ipos = _getFilteredIpos(durum);
    if (ipos.isEmpty) {
      if (durum == 'taslak') {
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.deepBlue.withOpacity(0.06),
                      shape: BoxShape.circle,
                    ),
                    child: PhosphorIcon(
                      PhosphorIconsRegular.hourglassMedium,
                      color: AppColors.deepBlue,
                      size: 32,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Şu an aktif taslak veri bulunmuyor',
                    style: GoogleFonts.inter(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'SPK tarafından yeni halka arz taslağı yayınlandığında burada listelenecektir.',
                    style: GoogleFonts.inter(
                      color: AppColors.textTertiary,
                      fontSize: 13,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        );
      }

      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            PhosphorIcon(
              PhosphorIconsRegular.tray,
              color: AppColors.border,
              size: 64,
            ),
            const SizedBox(height: 12),
            Text(
              _katilimFilter
                  ? 'Katılım endeksine uygun halka arz bulunamadı'
                  : 'Bu kategoride halka arz bulunamadı',
              style: GoogleFonts.inter(
                  color: AppColors.textTertiary, fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    final hasAd = AdService.isNativeAdLoaded('home');
    final adIndex = ipos.length >= 3 ? 3 : ipos.length;

    return RefreshIndicator(
      onRefresh: _loadData,
      color: AppColors.deepBlue,
      child: ListView.builder(
        padding: const EdgeInsets.only(top: 4, bottom: 80),
        itemCount: ipos.length + (hasAd ? 1 : 0) + (showSort ? 1 : 0),
        itemBuilder: (context, index) {
          if (showSort && index == 0) {
            return _buildSortRow();
          }
          final adjustedIndex = showSort ? index - 1 : index;
          if (hasAd && adjustedIndex == adIndex) {
            return AdService.buildNativeAdWidget('home');
          }
          final ipoIndex = hasAd && adjustedIndex > adIndex
              ? adjustedIndex - 1
              : adjustedIndex;
          if (ipoIndex >= ipos.length || ipoIndex < 0) {
            return const SizedBox.shrink();
          }
          return IpoCard(ipo: ipos[ipoIndex]);
        },
      ),
    );
  }

  Widget _buildSortRow() {
    String label;
    switch (_sortType) {
      case _SortType.tarihYeni: label = 'Tarih (Yeni → Eski)'; break;
      case _SortType.tarihEski: label = 'Tarih (Eski → Yeni)'; break;
      case _SortType.fiyatArtan: label = 'Fiyat (Düşük → Yüksek)'; break;
      case _SortType.fiyatAzalan: label = 'Fiyat (Yüksek → Düşük)'; break;
      case _SortType.isimAZ: label = 'İsim (A → Z)'; break;
      case _SortType.isimZA: label = 'İsim (Z → A)'; break;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: GestureDetector(
        onTap: () {
          showModalBottomSheet(
            context: context,
            backgroundColor: AppColors.background,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            builder: (_) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Sıralama',
                      style: GoogleFonts.inter(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  ..._SortType.values.map((s) {
                    String text;
                    PhosphorIconData icon;
                    switch (s) {
                      case _SortType.tarihYeni: text = 'Tarih (Yeni → Eski)'; icon = PhosphorIconsRegular.calendarBlank; break;
                      case _SortType.tarihEski: text = 'Tarih (Eski → Yeni)'; icon = PhosphorIconsRegular.calendarBlank; break;
                      case _SortType.fiyatArtan: text = 'Fiyat (Düşük → Yüksek)'; icon = PhosphorIconsRegular.trendUp; break;
                      case _SortType.fiyatAzalan: text = 'Fiyat (Yüksek → Düşük)'; icon = PhosphorIconsRegular.trendDown; break;
                      case _SortType.isimAZ: text = 'İsim (A → Z)'; icon = PhosphorIconsRegular.sortAscending; break;
                      case _SortType.isimZA: text = 'İsim (Z → A)'; icon = PhosphorIconsRegular.sortDescending; break;
                    }
                    return ListTile(
                      leading: PhosphorIcon(icon,
                          color: _sortType == s
                              ? AppColors.deepBlue
                              : AppColors.textTertiary,
                          size: 20),
                      title: Text(
                        text,
                        style: GoogleFonts.inter(
                          color: _sortType == s
                              ? AppColors.deepBlue
                              : AppColors.textSecondary,
                          fontSize: 14,
                          fontWeight: _sortType == s
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
                      ),
                      trailing: _sortType == s
                          ? PhosphorIcon(PhosphorIconsRegular.check,
                              color: AppColors.deepBlue, size: 18)
                          : null,
                      onTap: () {
                        setState(() => _sortType = s);
                        Navigator.pop(context);
                      },
                    );
                  }),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          );
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PhosphorIcon(PhosphorIconsRegular.funnelSimple,
                  size: 14, color: AppColors.deepBlue),
              const SizedBox(width: 6),
              Text(
                label,
                style: GoogleFonts.inter(
                  color: AppColors.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 4),
              PhosphorIcon(PhosphorIconsRegular.caretDown,
                  size: 14, color: AppColors.textTertiary),
            ],
          ),
        ),
      ),
    );
  }
}
