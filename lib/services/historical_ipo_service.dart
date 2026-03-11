import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'ipo_service.dart';

// ─── Model ───────────────────────────────────────────────────────────────────

class HistoricalIpo {
  final String sirketKodu;
  final String sirketAdi;

  // Statik (GitHub ipos.json'dan, sonsuza kadar cache)
  final double arzFiyati;
  final String kisiBasiLot; // Artık String (örn: "50 Lot")
  final int toplamLot;
  final double bireyselLot;
  final int bireyselYuzde;
  final DateTime islemTarihi;
  final bool katilimEndeksi;
  final String? sektor;
  final String? fonKullanim;

  // Yarı-statik (Yahoo Finance'den, sadece 1 kez çekilir)
  List<double> sparkline;
  List<String> sparklineDates;
  bool? staticFetched;
  DateTime? staticFetchedAt;

  // Dinamik (RTDB'den — RealtimePriceService tarafından doldurulur)
  double? guncelFiyat;
  DateTime? priceUpdatedAt;

  HistoricalIpo({
    required this.sirketKodu,
    required this.sirketAdi,
    required this.arzFiyati,
    required this.kisiBasiLot,
    required this.toplamLot,
    this.bireyselLot = 0.0,
    this.bireyselYuzde = 0,
    required this.islemTarihi,
    this.katilimEndeksi = false,
    this.sektor,
    this.fonKullanim,
    this.sparkline = const [],
    this.sparklineDates = const [],
    this.staticFetched,
    this.staticFetchedAt,
    this.guncelFiyat,
    this.priceUpdatedAt,
  });

  // — Hesaplanan alanlar —

  double? get ilkGunKapanis {
    if (sparkline.isNotEmpty) return sparkline.first;
    return null;
  }

  double? get maxFiyat {
    if (sparkline.isEmpty) return null;
    return sparkline.reduce((a, b) => a > b ? a : b);
  }

  double? get minFiyat {
    if (sparkline.isEmpty) return null;
    return sparkline.reduce((a, b) => a < b ? a : b);
  }

  int? get tavanGunSayisi {
    if (sparkline.isEmpty || arzFiyati <= 0) return null;
    int count = 0;
    double prev = arzFiyati;

    for (final price in sparkline) {
      if (prev <= 0) break;
      final yuzde = (price - prev) / prev;
      // BIST tavan kuralı: ~%10. Tolerans için %9.5 üstü tavan sayılır.
      if (yuzde >= 0.095) {
        count++;
        prev = price;
      } else {
        break; // Tavan bozdu
      }
    }
    return count > 0 ? count : null;
  }

  double get getiviYuzde {
    if (guncelFiyat == null || arzFiyati <= 0) return 0;
    return ((guncelFiyat! - arzFiyati) / arzFiyati) * 100;
  }

  double get ilkGunGetiri {
    if (ilkGunKapanis == null || arzFiyati <= 0) return 0;
    return ((ilkGunKapanis! - arzFiyati) / arzFiyati) * 100;
  }

  double get gunlukGetiriYuzde {
    if (guncelFiyat == null || sparkline.length < 2) return 0;
    
    // Grafiğin sonuna anlık fiyatı eklediğimiz/güncellediğimiz için,
    // dünkü kapanış bir önceki indisteki fiyattır.
    final dunuAralik = sparklineDates.isNotEmpty && sparklineDates.last.startsWith(
          '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}-${DateTime.now().day.toString().padLeft(2, '0')}',
        );

    final prevIndex = dunuAralik ? sparkline.length - 2 : sparkline.length - 1;
    
    if (prevIndex < 0) return 0;
    
    final dunKapanis = sparkline[prevIndex];
    if (dunKapanis <= 0) return 0;
    return ((guncelFiyat! - dunKapanis) / dunKapanis) * 100;
  }

  bool get tavanMi {
    if (sparkline.length < 2 || guncelFiyat == null) return false;
    final prev = sparkline[sparkline.length - 2];
    if (prev <= 0) return false;
    return (guncelFiyat! - prev) / prev >= 0.095;
  }

  static int _safeInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is double) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  // ── Helper Metodları (Gizlenmiş veya Silinmiş) ──

  /// fiyat_gecmisi map → sorted sparkline list
  static List<double> _buildSparkline(Map<String, dynamic> j) {
    // Önce mevcut sparkline varsa onu kullan
    final existing = j['sparkline'] as List<dynamic>?;
    if (existing != null && existing.isNotEmpty) {
      return existing.map((e) => (e as num).toDouble()).toList();
    }
    // fiyat_gecmisi map'ten oluştur
    final gecmis = j['fiyat_gecmisi'];
    if (gecmis is Map && gecmis.isNotEmpty) {
      final sorted = gecmis.entries.toList()
        ..sort((a, b) => a.key.toString().compareTo(b.key.toString()));
      return sorted
          .where((e) => e.value != null)
          .map((e) {
            try { return (e.value as num).toDouble(); }
            catch (_) { return 0.0; }
          })
          .toList();
    }
    return [];
  }

  /// fiyat_gecmisi map → sorted date list
  static List<String> _buildSparklineDates(Map<String, dynamic> j) {
    // Önce mevcut sparkline_dates varsa onu kullan
    final existing = j['sparkline_dates'] as List<dynamic>?;
    if (existing != null && existing.isNotEmpty) {
      return existing.map((e) => e.toString()).toList();
    }
    // fiyat_gecmisi map'ten oluştur
    final gecmis = j['fiyat_gecmisi'];
    if (gecmis is Map && gecmis.isNotEmpty) {
      final sorted = gecmis.keys.map((k) => k.toString()).toList()..sort();
      return sorted;
    }
    return [];
  }

  /// İlk işlem tarihini bul: bist_ilk_islem_tarihi → fiyat_gecmisi'nin ilk günü → fallback
  static DateTime _resolveIslemTarihi(Map<String, dynamic> j) {
    // 1. bist_ilk_islem_tarihi veya alternatif alanlar
    final dateStr = (j['bist_ilk_islem_tarihi'] ?? j['borsada_islem_tarihi'] ?? j['islem_tarihi'] ?? '').toString();
    if (dateStr.isNotEmpty) {
      final dt = _parseTarihNullable(dateStr);
      if (dt != null) return dt;
    }
    // 2. fiyat_gecmisi map'inin en eski tarihi
    final gecmis = j['fiyat_gecmisi'];
    if (gecmis is Map && gecmis.isNotEmpty) {
      final dates = gecmis.keys.map((k) => k.toString()).toList()..sort();
      final dt = DateTime.tryParse(dates.first);
      if (dt != null) return dt;
    }
    // 3. Fallback
    return DateTime.now();
  }

  static const _ayMap = {
    'ocak': 1, 'şubat': 2, 'mart': 3, 'nisan': 4,
    'mayıs': 5, 'haziran': 6, 'temmuz': 7, 'ağustos': 8,
    'eylül': 9, 'ekim': 10, 'kasım': 11, 'aralık': 12,
  };

  static DateTime? _parseTarihNullable(String s) {
    if (s.isEmpty) return null;
    final iso = DateTime.tryParse(s);
    if (iso != null) return iso;
    try {
      if (s.contains('.')) {
        final part = s.split(' - ').last.trim().split(' ').first.trim();
        final parts = part.split('.');
        if (parts.length == 3) {
          return DateTime(int.parse(parts[2]), int.parse(parts[1]), int.parse(parts[0]));
        }
      }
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
    return null;
  }

  factory HistoricalIpo.fromJson(Map<String, dynamic> j) {
    return HistoricalIpo(
      sirketKodu: (j['sirket_kodu'] ?? j['kod'] ?? '').toString().toUpperCase(),
      sirketAdi: j['sirket_adi'] ?? j['ad'] ?? '',
      arzFiyati: (j['arz_fiyati'] ?? 0).toDouble(),
      kisiBasiLot: (j['kisi_basi_lot'] ?? '').toString(),
      toplamLot: _safeInt(j['toplam_lot']),
      bireyselLot: (j['bireysel_lot'] ?? 0).toDouble(),
      bireyselYuzde: _safeInt(j['bireysel_yuzde']),
      islemTarihi: _resolveIslemTarihi(j),
      katilimEndeksi: j['katilim_endeksine_uygun'] ?? j['katilim'] ?? false,
      sektor: j['sektor'] as String?,
      fonKullanim: j['fon_kullanim_yeri'] is String
          ? j['fon_kullanim_yeri']
          : null,
      sparkline:
          _buildSparkline(j),
      sparklineDates:
          _buildSparklineDates(j),
      staticFetched: j['static_fetched'] as bool?,
      staticFetchedAt: j['static_fetched_at'] != null
          ? DateTime.tryParse(j['static_fetched_at'])
          : null,
      guncelFiyat: (j['guncel_fiyat'] as num?)?.toDouble(),
      priceUpdatedAt: j['price_updated_at'] != null
          ? DateTime.tryParse(j['price_updated_at'])
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'sirket_kodu': sirketKodu,
    'sirket_adi': sirketAdi,
    'arz_fiyati': arzFiyati,
    'kisi_basi_lot': kisiBasiLot,
    'toplam_lot': toplamLot,
    'bireysel_lot': bireyselLot,
    'bireysel_yuzde': bireyselYuzde,
    'borsada_islem_tarihi': islemTarihi.toIso8601String(),
    'bist_ilk_islem_tarihi': islemTarihi.toIso8601String(),
    'katilim_endeksine_uygun': katilimEndeksi,
    'sektor': sektor,
    'fon_kullanim_yeri': fonKullanim,
    'sparkline': sparkline,
    'sparkline_dates': sparklineDates,
    'fiyat_gecmisi': Map.fromIterables(
      sparklineDates.take(sparkline.length),
      sparkline.take(sparklineDates.length),
    ),
    'static_fetched': staticFetched,
    'static_fetched_at': staticFetchedAt?.toIso8601String(),
    'guncel_fiyat': guncelFiyat,
    'price_updated_at': priceUpdatedAt?.toIso8601String(),
  };
}

// ─── Servis ──────────────────────────────────────────────────────────────────

class HistoricalIpoService {
  static const String _boxName = 'historical_ipos_v6';
  static const String _metaBoxName = 'historical_ipos_meta';

  // Firestore'dan kaç saatte bir taze veri çekilir
  static const Duration _staticCacheTtl = Duration(hours: 24);

  static Future<void> init() async {
    await Hive.openBox(_boxName);
    await Hive.openBox(_metaBoxName);
  }

  // ─── Cache IO ──────────────────────────────────────────────────────────────

  static List<HistoricalIpo> loadFromCache() {
    final box = Hive.box(_boxName);
    final raw = box.get('data');
    if (raw == null) return [];
    try {
      final list = json.decode(raw as String) as List;
      return list
          .map((e) => HistoricalIpo.fromJson(e as Map<String, dynamic>))
          .where(_isNotDummy)
          .toList();
    } catch (e) {
      debugPrint('Cache okuma hatası: $e');
      return [];
    }
  }

  static Future<void> saveToCache(List<HistoricalIpo> ipos) async {
    final box = Hive.box(_boxName);
    await box.put('data', json.encode(ipos.map((e) => e.toJson()).toList()));
  }

  /// Deneme / test amaçlı girişleri filtrele
  static bool _isNotDummy(HistoricalIpo i) {
    final kodOk = i.sirketKodu.toUpperCase() != 'ORNEK';
    final adOk = !i.sirketAdi.toLowerCase().contains('örnek');
    return kodOk && adOk;
  }

  static DateTime? _lastStaticFetch() {
    final box = Hive.box(_metaBoxName);
    final raw = box.get('static_fetched_at') as String?;
    return raw != null ? DateTime.tryParse(raw) : null;
  }

  static Future<void> _markStaticFetched() async {
    final box = Hive.box(_metaBoxName);
    await box.put('static_fetched_at', DateTime.now().toIso8601String());
  }

  static bool get _staticCacheExpired {
    final last = _lastStaticFetch();
    if (last == null) return true;
    return DateTime.now().difference(last) > _staticCacheTtl;
  }

  // ─── Firestore Okuma ──────────────────────────────────────────────────────

  /// Firestore'daki 'halka_arzlar' koleksiyonundan islem belgelerini çeker (24h cache)
  static Future<List<HistoricalIpo>?> _fetchFromFirestore() async {
    try {
      debugPrint('[Firestore] islem belgeler çekiliyor...');
      final cutoff = DateTime.now().subtract(const Duration(days: 365));
      debugPrint('[Firestore] cutoff date: $cutoff');
      
      final List<HistoricalIpo> ipos = [];

      // 🔥 SINGLE-FETCH OPTİMİZASYONU:
      // Eğer Ana Sayfa (IpoService) bu verileri zaten çekmişse, 
      // Firestore'a gidip boşa 20 okuma yapma, direkt RAM'deki paylaşılan listeyi kullan.
      if (IpoService.sharedPayload != null && IpoService.sharedPayload!.isNotEmpty) {
        debugPrint('[Firestore] 🚀 IpoService RAM bellek (sharedPayload) kullanılıyor, 0 Okuma Maliyeti!');
        for (var data in IpoService.sharedPayload!) {
          if (data['durum'] == 'islem') {
            try {
              final ipo = HistoricalIpo.fromJson(data);
              if (_isNotDummy(ipo)) {
                if (ipo.islemTarihi.isAfter(cutoff)) {
                  ipos.add(ipo);
                }
              }
            } catch (e) {
              debugPrint('[Parse Error - RAM]: $e');
            }
          }
        }
      } else {
        // RAM'de yoksa mecbur Firestore'a git
        final snapshot = await FirebaseFirestore.instance
            .collection('halka_arzlar')
            .get(GetOptions(source: kIsWeb ? Source.server : Source.serverAndCache));

        for (var doc in snapshot.docs) {
          final data = doc.data();
          if (data['durum'] == 'islem') {
            try {
              final ipo = HistoricalIpo.fromJson(data);
              if (_isNotDummy(ipo)) {
                if (ipo.islemTarihi.isAfter(cutoff)) {
                  ipos.add(ipo);
                } else {
                  debugPrint('[Skip] ${ipo.sirketKodu} islemTarihi (${ipo.islemTarihi}) is before cutoff.');
                }
              }
            } catch (e, stacktrace) {
              debugPrint('[Parse Error] ${doc.id}: $e');
              debugPrint('$stacktrace');
            }
          }
        }
      }

      ipos.sort((a, b) => b.islemTarihi.compareTo(a.islemTarihi));

      debugPrint('[Firestore ✓] ${ipos.length} islem IPO çekildi.');
      await _markStaticFetched();
      return ipos;
    } catch (e) {
      debugPrint('[Firestore] Okuma hatası: $e');
      return null;
    }
  }

  // ─── Ana Yükleme ───────────────────────────────────────────────────────────

  /// Cache'ten hemen yükle, arka planda GitHub'dan güncelle
  static Future<List<HistoricalIpo>> loadAll() async {
    final cached = loadFromCache();

    // Cache geçerliyse hemen dön
    if (cached.isNotEmpty && !_staticCacheExpired) {
      debugPrint('[HistoricalIpo] Cache geçerli, direkt kullanılıyor.');
      return cached;
    }

    // Firestore'dan taze veri çek
    final fresh = await _fetchFromFirestore();
    if (fresh == null || fresh.isEmpty) {
      // İndirme başarısız — cache'i kullan
      return cached;
    }

    // Artık ipos.json'un içerisinde semi-statik alanlar (sparkline, max, vb.) doğrudan yer alıyor.
    // Ancak eger GitHub'dan inen dosyada bazi alanlar bos ise diye onceki cache'den aktarmaca yapabiliriz.
    final cachedMap = {for (final i in cached) i.sirketKodu: i};
    for (final ipo in fresh) {
      if (ipo.staticFetched != true) {
        final old = cachedMap[ipo.sirketKodu];
        if (old != null && old.staticFetched == true) {
          ipo.sparkline = old.sparkline;
          ipo.staticFetched = old.staticFetched;
          ipo.staticFetchedAt = old.staticFetchedAt;
        }
      }

      // RTDB fiyatları ipos.json icinde gelmez, o yuzden eger varsa eski fiyatlari koru.
      // (Bunu loadAll cagrildiktan sonraki _fetchPrices asamasinda zaten tazeleyecegiz)
      final old = cachedMap[ipo.sirketKodu];
      if (old != null) {
        ipo.guncelFiyat = old.guncelFiyat;
        ipo.priceUpdatedAt = old.priceUpdatedAt;
      }
    }

    await saveToCache(fresh);
    return fresh;
  }

  static void applyRtdbPrices(
    List<HistoricalIpo> ipos,
    Map<String, double> prices,
  ) {
    for (final ipo in ipos) {
      final price = prices[ipo.sirketKodu];
      if (price != null) {
        ipo.guncelFiyat = price;
        ipo.priceUpdatedAt = DateTime.now();
        
        // Grafiğin de güncel fiyatla beslenmesi için son noktayı güncelle veya ekle
        if (ipo.sparkline.isNotEmpty) {
          final todayStr = '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}-${DateTime.now().day.toString().padLeft(2, '0')}';
          
          if (ipo.sparklineDates.isNotEmpty && ipo.sparklineDates.last.startsWith(todayStr)) {
            // Son nokta zaten bugünün verisi ise, üstüne yaz
            ipo.sparkline[ipo.sparkline.length - 1] = price;
          } else {
            // Bugünün verisi değilse, grafiğin sonuna bugünün anlık fiyatı olarak ekle
            ipo.sparkline.add(price);
            ipo.sparklineDates.add(DateTime.now().toIso8601String());
          }
        }
      }
    }
  }
}
