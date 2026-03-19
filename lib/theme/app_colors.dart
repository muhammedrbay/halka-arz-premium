import 'package:flutter/material.dart';

/// Uygulama genelinde kullanılan renk paleti
/// Sadece DeepBlue ve LightBlue ana renkler — gradient yok, gölge yok
class AppColors {
  AppColors._();

  // ── Ana Renkler ──
  // Kapkara görünümü kırıp, modern bir 'Slate' (Koyu Çelik/Gece Mavisi) tonuna çektik.
  // Bu sayede MCARD gibi etiketler şık duracak, alt bar da kömür gibi görünmeyecek.
  static const deepBlue = Color(0xFF334155); 
  static const lightBlue = Color(0xFF3B82F6); 

  // ── Arka Plan & Yüzey ──
  static const background = Color(0xFFFFFFFF);
  static const surface = Color(0xFFF8FAFC);
  static const surfaceSecondary = Color(0xFFEDF1F7);

  // ── Metin ──
  // Metinleri de çok sert siyahtan, yumuşak koyu gri-maviye çektik
  static const textPrimary = Color(0xFF334155); 
  static const textSecondary = Color(0xFF64748B);
  static const textTertiary = Color(0xFF94A3B8);

  // ── Kenarlar ──
  static const border = Color(0xFFE2E8F0);
  static const borderLight = Color(0xFFF1F5F9);

  // ── Semantik (Finans standartları — kar/zarar) ──
  static const profit = Color(0xFF10B981);
  static const loss = Color(0xFFEF4444);

  // ── Tab / Aktif Eleman ──
  // Alt bar nispeten koyu kalacağı için, yanan ikon çok parlak bir mavi olsun
  static const activeTab = Color(0xFF38BDF8); 
  static const inactiveTab = Color(0xFF94A3B8);
}