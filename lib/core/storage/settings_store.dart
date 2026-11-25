import 'dart:convert';

import 'package:detection_engine/detection_engine.dart';
import 'package:document_engine/document_engine.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User preferences. Remote configuration can never override the privacy
/// invariants: consent for cloud processing is always required and original
/// content is never sent, regardless of these settings.
class AppSettings {
  const AppSettings({
    this.onboardingDone = false,
    this.localOnlyMode = false,
    this.keepHistory = true,
    this.developerMode = false,
    this.disabledCategories = const {},
    this.redactionStyle = RedactionStyle.blackout,
    this.themeMode = ThemeMode.system,
    this.useOnDeviceAiForDetection = true,
  });

  final bool onboardingDone;

  /// When on, no cloud request is ever made (even with consent).
  final bool localOnlyMode;

  /// Keep minimal metadata history (no content).
  final bool keepHistory;
  final bool developerMode;
  final Set<SensitiveCategory> disabledCategories;
  final RedactionStyle redactionStyle;
  final ThemeMode themeMode;
  final bool useOnDeviceAiForDetection;

  DetectionOptions get detectionOptions =>
      DetectionOptions(developerMode: developerMode, disabledCategories: disabledCategories);

  AppSettings copyWith({
    bool? onboardingDone,
    bool? localOnlyMode,
    bool? keepHistory,
    bool? developerMode,
    Set<SensitiveCategory>? disabledCategories,
    RedactionStyle? redactionStyle,
    ThemeMode? themeMode,
    bool? useOnDeviceAiForDetection,
  }) {
    return AppSettings(
      onboardingDone: onboardingDone ?? this.onboardingDone,
      localOnlyMode: localOnlyMode ?? this.localOnlyMode,
      keepHistory: keepHistory ?? this.keepHistory,
      developerMode: developerMode ?? this.developerMode,
      disabledCategories: disabledCategories ?? this.disabledCategories,
      redactionStyle: redactionStyle ?? this.redactionStyle,
      themeMode: themeMode ?? this.themeMode,
      useOnDeviceAiForDetection: useOnDeviceAiForDetection ?? this.useOnDeviceAiForDetection,
    );
  }

  Map<String, Object> toJson() => {
        'onboardingDone': onboardingDone,
        'localOnlyMode': localOnlyMode,
        'keepHistory': keepHistory,
        'developerMode': developerMode,
        'disabledCategories': disabledCategories.map((c) => c.wireName).toList(),
        'redactionStyle': redactionStyle.name,
        'themeMode': themeMode.name,
        'useOnDeviceAiForDetection': useOnDeviceAiForDetection,
      };

  static AppSettings fromJson(Map<String, Object?> j) {
    final disabled = <SensitiveCategory>{};
    for (final w in (j['disabledCategories'] as List?) ?? const []) {
      final c = SensitiveCategory.fromWire(w);
      if (c != null) disabled.add(c);
    }
    return AppSettings(
      onboardingDone: j['onboardingDone'] == true,
      localOnlyMode: j['localOnlyMode'] == true,
      keepHistory: j['keepHistory'] != false,
      developerMode: j['developerMode'] == true,
      disabledCategories: disabled,
      redactionStyle: RedactionStyle.values.firstWhere(
        (s) => s.name == j['redactionStyle'],
        orElse: () => RedactionStyle.blackout,
      ),
      themeMode: ThemeMode.values.firstWhere(
        (m) => m.name == j['themeMode'],
        orElse: () => ThemeMode.system,
      ),
      useOnDeviceAiForDetection: j['useOnDeviceAiForDetection'] != false,
    );
  }
}

class SettingsCubit extends Cubit<AppSettings> {
  SettingsCubit(this._prefs) : super(_load(_prefs));

  static const _key = 'settings.v1';
  final SharedPreferences _prefs;

  static AppSettings _load(SharedPreferences prefs) {
    final raw = prefs.getString(_key);
    if (raw == null) return const AppSettings();
    try {
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, Object?>);
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> update(AppSettings Function(AppSettings s) change) async {
    final next = change(state);
    emit(next);
    await _prefs.setString(_key, jsonEncode(next.toJson()));
  }

  Future<void> completeOnboarding() => update((s) => s.copyWith(onboardingDone: true));
  Future<void> setLocalOnly(bool v) => update((s) => s.copyWith(localOnlyMode: v));
  Future<void> setKeepHistory(bool v) => update((s) => s.copyWith(keepHistory: v));
  Future<void> setDeveloperMode(bool v) => update((s) => s.copyWith(developerMode: v));
  Future<void> setRedactionStyle(RedactionStyle v) => update((s) => s.copyWith(redactionStyle: v));
  Future<void> setThemeMode(ThemeMode v) => update((s) => s.copyWith(themeMode: v));
  Future<void> setUseOnDeviceAi(bool v) => update((s) => s.copyWith(useOnDeviceAiForDetection: v));

  Future<void> toggleCategory(SensitiveCategory c, bool enabled) => update((s) {
        final next = {...s.disabledCategories};
        enabled ? next.remove(c) : next.add(c);
        return s.copyWith(disabledCategories: next);
      });
}
