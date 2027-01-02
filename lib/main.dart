import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'services/network_alert_rules.dart';
import 'services/registered_radio_readings.dart';
import 'services/network_diagnostics.dart';
import 'services/wifi_channel_analyzer.dart';
import 'services/connected_wifi_info.dart';
import 'services/wifi_network_metadata.dart';
import 'services/wifi_security_advisor.dart';
import 'services/wifi_scan_freshness.dart';
import 'services/udp_dns_diagnostics.dart';
import 'services/internet_speed_test.dart';
import 'services/signal_history_analytics.dart';
import 'services/update_manifest_verifier.dart';
import 'services/update_download_progress_label.dart';
import 'services/cell_tower_locator.dart';
import 'services/serving_cell_lookup_guard.dart';
import 'services/serving_cell_read_gate.dart';
import 'services/verified_lookup_cell.dart';
import 'services/tower_distance.dart';
import 'services/tower_gps_freshness.dart';
import 'services/gps_acquisition_policy.dart';

class _UpdateSizeLimitException implements Exception {
  const _UpdateSizeLimitException();
}

class AppPreferences {
  static final ValueNotifier<bool> english = ValueNotifier<bool>(false);
  static final ValueNotifier<ThemeMode> themeMode = ValueNotifier<ThemeMode>(ThemeMode.dark);
  static final ValueNotifier<int> accentIndex = ValueNotifier<int>(0);
  static final ValueNotifier<bool> networkAlertsEnabled = ValueNotifier<bool>(false);
  static final ValueNotifier<int> networkAlertRsrpThreshold = ValueNotifier<int>(
    NetworkAlertRules.defaultRsrpThresholdDbm,
  );

  static const List<Color> accentColors = <Color>[
    Color(0xFF16BCEB), Color(0xFF3B82F6), Color(0xFF8B5CF6),
    Color(0xFF10B981), Color(0xFFF59E0B), Color(0xFFEC4899),
    Color(0xFFEF4444), Color(0xFF14B8A6),
  ];

  static Future<File> _settingsFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/app-settings.json');
  }

  static Future<Map<String, dynamic>> _readSettings() async {
    try {
      final file = await _settingsFile();
      if (!await file.exists()) return <String, dynamic>{};
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return <String, dynamic>{};
  }

  static Future<void> load() async {
    final data = await _readSettings();
    english.value = data['language'] == 'en';
    themeMode.value = switch (data['themeMode']) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
    final savedAccent = ((data['accentIndex'] as num?)?.toInt() ?? 0)
        .clamp(0, accentColors.length - 1).toInt();
    accentIndex.value = savedAccent;
    networkAlertsEnabled.value = data['networkAlertsEnabled'] == true;
    final savedRsrpThreshold =
        (data['networkAlertRsrpThreshold'] as num?)?.toInt() ??
            NetworkAlertRules.defaultRsrpThresholdDbm;
    networkAlertRsrpThreshold.value =
        NetworkAlertRules.clampThreshold(savedRsrpThreshold);
  }

  static Future<void> _save(String key, Object value) async {
    try {
      final file = await _settingsFile();
      final data = await _readSettings();
      data[key] = value;
      await file.writeAsString(jsonEncode(data), flush: true);
    } catch (_) {
      // Preferences remain usable for this session if storage is unavailable.
    }
  }

  static Future<void> setEnglish(bool value) async {
    english.value = value;
    await _save('language', value ? 'en' : 'ar');
  }

  static Future<void> setThemeMode(ThemeMode value) async {
    themeMode.value = value;
    final encoded = switch (value) {
      ThemeMode.light => 'light',
      ThemeMode.system => 'system',
      ThemeMode.dark => 'dark',
    };
    await _save('themeMode', encoded);
  }

  static Future<void> setAccentIndex(int value) async {
    final safeValue = value.clamp(0, accentColors.length - 1).toInt();
    accentIndex.value = safeValue;
    await _save('accentIndex', safeValue);
  }

  static Future<void> setNetworkAlertsEnabled(bool value) async {
    networkAlertsEnabled.value = value;
    await _save('networkAlertsEnabled', value);
  }

  static void previewNetworkAlertRsrpThreshold(int value) {
    networkAlertRsrpThreshold.value = NetworkAlertRules.clampThreshold(value);
  }

  static Future<void> setNetworkAlertRsrpThreshold(int value) async {
    previewNetworkAlertRsrpThreshold(value);
    await _save('networkAlertRsrpThreshold', networkAlertRsrpThreshold.value);
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppPreferences.load();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  ThemeData _theme(Brightness brightness, Color accent) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: brightness)
        .copyWith(
      primary: accent,
      secondary: accent,
      surface: dark ? const Color(0xFF0D2038) : Colors.white,
      onSurface: dark ? Colors.white : const Color(0xFF182230),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: dark ? const Color(0xFF061426) : const Color(0xFFF3F6FA),
      appBarTheme: AppBarTheme(
        backgroundColor: dark ? const Color(0xFF071A31) : Colors.white,
        foregroundColor: dark ? Colors.white : const Color(0xFF172033),
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: dark ? Colors.white : const Color(0xFF172033),
          fontSize: 17,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ),
      cardTheme: CardThemeData(
        color: dark ? const Color(0xFF0D2038) : Colors.white,
        elevation: dark ? 0 : 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: dark ? const Color(0xFF041323) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([
          AppPreferences.english,
          AppPreferences.themeMode,
          AppPreferences.accentIndex,
          AppPreferences.networkAlertsEnabled,
          AppPreferences.networkAlertRsrpThreshold,
        ]),
        builder: (context, _) {
          final accent = AppPreferences.accentColors[AppPreferences.accentIndex.value];
          return MaterialApp(
            title: 'IRAQ NETWORK MONITOR',
            theme: _theme(Brightness.light, accent),
            darkTheme: _theme(Brightness.dark, accent),
            themeMode: AppPreferences.themeMode.value,
            builder: (context, child) => Directionality(
              textDirection: AppPreferences.english.value ? TextDirection.ltr : TextDirection.rtl,
              child: child ?? const SizedBox.shrink(),
            ),
            home: const MapScreen(),
          );
        },
      );
}

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with WidgetsBindingObserver {
  static const platform = MethodChannel('com.abrjiraq/tower');
  bool get isEnglish => AppPreferences.english.value;
  String tr(String ar, String en) => isEnglish ? en : ar;

  Future<void> showAboutDialog() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(children: [
          const Icon(Icons.cell_tower, color: Color(0xFF16BCEB)),
          const SizedBox(width: 10),
          Expanded(child: Text(tr('حول مراقب شبكات العراق', 'About Iraq Network Monitor'))),
        ]),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tr(
                'تطبيق لمراقبة وتحليل شبكات الهاتف المحمول والواي فاي ومساعدة المستخدم على فهم جودة الاتصال وتوثيق القياسات ميدانياً.',
                'An app for monitoring and analyzing mobile and Wi-Fi networks, understanding connection quality, and recording field measurements.',
              )),
              const SizedBox(height: 14),
              Text(tr('أهم الوظائف', 'Main features'), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              _aboutFeature(Icons.map_outlined, tr('خريطة وموقع قراءات الشبكة والأبراج المتاحة', 'Map and location of network readings and available towers')),
              _aboutFeature(Icons.signal_cellular_alt, tr('قراءات الإشارة مثل RSRP وRSRQ وRSSI وSINR حسب دعم الجهاز', 'Signal metrics such as RSRP, RSRQ, RSSI and SINR when supported by the device')),
              _aboutFeature(Icons.wifi, tr('فحص شبكات Wi-Fi القريبة ومعلوماتها المتاحة', 'Scan nearby Wi-Fi networks and available details')),
              _aboutFeature(Icons.history, tr('حفظ سجل القراءات ومراجعة القياسات السابقة', 'Save signal history and review previous measurements')),
              _aboutFeature(Icons.analytics_outlined, tr('تحليل سجل القياسات ومتوسطات الإشارة حسب الفترة الزمنية', 'Analyze measurement history and signal averages by time range')),
              _aboutFeature(Icons.route, tr('أدوات القياس الميداني وحساب القنوات وفقد المسار', 'Field-testing tools, channel calculations and path loss')),
              _aboutFeature(Icons.notifications_active_outlined, tr('تنبيهات تغيّر الشبكة مع إمكانية تخصيص حد ضعف الإشارة أثناء تشغيل التطبيق', 'Network-change alerts with a configurable weak-signal threshold while the app is running')),
              _aboutFeature(Icons.system_update_alt, tr('تحديثات موقّعة مع التحقق من سلامة ملف التحديث', 'Signed updates with package integrity verification')),
              const SizedBox(height: 12),
              Text(tr('ملاحظة: البيانات والقراءات تعتمد على صلاحيات أندرويد وموديل الهاتف وشركة الاتصالات؛ لذلك قد لا تتوفر كل المؤشرات على جميع الأجهزة.',
                  'Note: readings depend on Android permissions, phone model and carrier. Not every metric is available on every device.'),
                style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 12),
              Text('${tr('الإصدار', 'Version')}: ${info.version}+${info.buildNumber}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              Text('© 2026 Iraq Network Monitor', style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(tr('إغلاق', 'Close')))],
      ),
    );
  }

  Widget _aboutFeature(IconData icon, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
      const SizedBox(width: 9),
      Expanded(child: Text(text)),
    ]),
  );

  Future<void> showChangelogDialog() async {
    List<Map<String, dynamic>> releases = <Map<String, dynamic>>[];
    var loading = true;
    String? loadError;
    try {
      final response = await http.get(
        Uri.parse('https://mahmoudaljuorany.store/updates/iraq-network-monitor/changelog.json'),
        headers: const {'Cache-Control': 'no-cache', 'Pragma': 'no-cache'},
      ).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) throw Exception('HTTP ${response.statusCode}');
      final decoded = jsonDecode(response.body);
      if (decoded is! Map || decoded['releases'] is! List) {
        throw const FormatException('Invalid changelog format');
      }
      releases = (decoded['releases'] as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      loading = false;
    } catch (_) {
      loading = false;
      loadError = tr('تعذّر تحميل سجل التغييرات حالياً. جرّب مرة أخرى عند توفر الإنترنت.',
          'Could not load the change history. Please try again when internet is available.');
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(children: [
          const Icon(Icons.history, color: Color(0xFF16BCEB)),
          const SizedBox(width: 10),
          Expanded(child: Text(tr('سجل التغييرات', 'What’s new'))),
        ]),
        content: SizedBox(
          width: double.maxFinite,
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : loadError != null
                  ? Text(loadError)
                  : releases.isEmpty
                      ? Text(tr('لا توجد تغييرات مسجلة بعد.', 'No changes have been recorded yet.'))
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: releases.length,
                          separatorBuilder: (_, __) => const Divider(),
                          itemBuilder: (_, index) {
                            final release = releases[index];
                            final notesKey = isEnglish ? 'notes_en' : 'notes_ar';
                            final notes = release[notesKey] is List
                                ? (release[notesKey] as List).map((item) => item.toString()).toList()
                                : <String>[];
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${tr('الإصدار', 'Version')} ${release['version'] ?? '—'}',
                                    style: const TextStyle(fontWeight: FontWeight.bold)),
                                if ((release['date'] ?? '').toString().isNotEmpty)
                                  Text(release['date'].toString(), style: Theme.of(context).textTheme.bodySmall),
                                const SizedBox(height: 6),
                                ...notes.map((note) => Padding(
                                  padding: const EdgeInsets.only(bottom: 5),
                                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    const Text('•  '),
                                    Expanded(child: Text(note)),
                                  ]),
                                )),
                              ],
                            );
                          },
                        ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(tr('إغلاق', 'Close')))],
      ),
    );
  }

  Future<void> showSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (sheetContext) => ValueListenableBuilder<bool>(
        valueListenable: AppPreferences.english,
        builder: (context, english, _) => SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(english ? 'Settings' : 'الإعدادات', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.language, color: Colors.lightBlueAccent),
                title: Text(english ? 'App language' : 'لغة التطبيق', style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
                trailing: DropdownButton<bool>(
                  value: english, dropdownColor: Theme.of(context).colorScheme.surface,
                  underline: const SizedBox.shrink(),
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
                  items: const [
                    DropdownMenuItem(value: false, child: Text('العربية')),
                    DropdownMenuItem(value: true, child: Text('English')),
                  ],
                  onChanged: (value) { if (value != null) AppPreferences.setEnglish(value); },
                ),
              ),
              ValueListenableBuilder<ThemeMode>(
                valueListenable: AppPreferences.themeMode,
                builder: (context, selectedMode, _) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.contrast, color: Theme.of(context).colorScheme.primary),
                  title: Text(english ? 'Appearance' : 'مظهر التطبيق'),
                  trailing: DropdownButton<ThemeMode>(
                    value: selectedMode,
                    dropdownColor: Theme.of(context).colorScheme.surface,
                    underline: const SizedBox.shrink(),
                    items: [
                      DropdownMenuItem(value: ThemeMode.dark, child: Text(english ? 'Dark' : 'داكن')),
                      DropdownMenuItem(value: ThemeMode.light, child: Text(english ? 'Light' : 'فاتح')),
                      DropdownMenuItem(value: ThemeMode.system, child: Text(english ? 'System' : 'حسب الجهاز')),
                    ],
                    onChanged: (value) {
                      if (value != null) AppPreferences.setThemeMode(value);
                    },
                  ),
                ),
              ),
              ValueListenableBuilder<int>(
                valueListenable: AppPreferences.accentIndex,
                builder: (context, selectedAccent, _) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(english ? 'Accent color' : 'لون التطبيق',
                          style: Theme.of(context).textTheme.bodyMedium),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        children: List.generate(AppPreferences.accentColors.length, (index) {
                          final color = AppPreferences.accentColors[index];
                          final selected = index == selectedAccent;
                          return InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => AppPreferences.setAccentIndex(index),
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: color,
                                border: Border.all(
                                  color: selected ? Theme.of(context).colorScheme.onSurface : Colors.transparent,
                                  width: selected ? 3 : 1,
                                ),
                              ),
                              child: selected ? const Icon(Icons.check, color: Colors.white, size: 19) : null,
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: AppPreferences.networkAlertsEnabled,
                builder: (context, enabled, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      secondary: Icon(Icons.notifications_active_outlined,
                          color: Theme.of(context).colorScheme.primary),
                      title: Text(english ? 'Network alerts' : 'تنبيهات الشبكة'),
                      subtitle: Text(english
                          ? 'While the app is open: signal drops, cell changes and 5G detection'
                          : 'أثناء فتح التطبيق: ضعف الإشارة وتغيّر البرج واكتشاف 5G'),
                      value: enabled,
                      onChanged: (value) async {
                        if (value) {
                          final permission = await Permission.notification.request();
                          if (!permission.isGranted) {
                            if (sheetContext.mounted) {
                              ScaffoldMessenger.of(sheetContext).showSnackBar(
                                SnackBar(content: Text(english
                                    ? 'Allow notifications in Android settings to enable alerts.'
                                    : 'اسمح بالإشعارات من إعدادات أندرويد لتفعيل التنبيهات.')),
                              );
                            }
                            return;
                          }
                        }
                        await AppPreferences.setNetworkAlertsEnabled(value);
                      },
                    ),
                    if (enabled)
                      ValueListenableBuilder<int>(
                        valueListenable: AppPreferences.networkAlertRsrpThreshold,
                        builder: (context, threshold, _) => Padding(
                          padding: const EdgeInsetsDirectional.only(
                              start: 44, end: 8, bottom: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      english
                                          ? 'Weak-signal alert threshold (RSRP)'
                                          : 'حد تنبيه ضعف الإشارة (RSRP)',
                                      style: Theme.of(context).textTheme.bodyMedium,
                                    ),
                                  ),
                                  Text(
                                    '$threshold dBm',
                                    style: const TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                              Text(
                                english
                                    ? 'Notify when RSRP reaches this value or lower.'
                                    : 'يصدر التنبيه عندما تصل قراءة RSRP إلى هذه القيمة أو أقل.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              Slider(
                                min: NetworkAlertRules.minRsrpThresholdDbm.toDouble(),
                                max: NetworkAlertRules.maxRsrpThresholdDbm.toDouble(),
                                divisions: NetworkAlertRules.rsrpThresholdSteps,
                                value: threshold.toDouble(),
                                label: '$threshold dBm',
                                onChanged: (value) =>
                                    AppPreferences.previewNetworkAlertRsrpThreshold(
                                  value.round(),
                                ),
                                onChangeEnd: (value) {
                                  AppPreferences.setNetworkAlertRsrpThreshold(
                                    value.round(),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.info_outline, color: Theme.of(context).colorScheme.primary),
                title: Text(english ? 'About the app' : 'حول التطبيق'),
                subtitle: Text(english ? 'What the app does and how to use its tools' : 'شرح التطبيق وأقسامه وطريقة استخدامه'),
                onTap: () { Navigator.of(sheetContext).pop(); showAboutDialog(); },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.history, color: Theme.of(context).colorScheme.primary),
                title: Text(english ? 'Change history' : 'سجل التغييرات'),
                subtitle: Text(english ? 'Features and fixes in each version' : 'الإضافات والتحسينات في كل إصدار'),
                onTap: () { Navigator.of(sheetContext).pop(); showChangelogDialog(); },
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: checkingForUpdates ? null : () { Navigator.of(sheetContext).pop(); checkForUpdates(showPrompt: true); },
                icon: checkingForUpdates ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.system_update_alt),
                label: Text(english ? 'Update app / Check for updates' : 'تحديث التطبيق / فحص التحديثات'),
              ),
              if (updateStatus.isNotEmpty) Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(updateStatus, style: const TextStyle(color: Colors.orangeAccent, fontSize: 12)),
              ),
              if (pendingVersion != null) ...[
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  onPressed: showUpdateDialog,
                  icon: Icon(pendingApkPath != null ? Icons.install_mobile : Icons.download),
                  label: Text(pendingApkPath != null
                      ? (english ? 'Install update $pendingVersion' : 'تثبيت التحديث $pendingVersion')
                      : (english ? 'Download update $pendingVersion' : 'تنزيل التحديث $pendingVersion')),
                ),
              ],
              ]),
            ),
          ),
        ),
      ),
    );
  }

  static const String versionUrl =
      'https://mahmoudaljuorany.store/updates/iraq-network-monitor/version.json';
  static const String manifestPublicKeyBase64 = String.fromEnvironment(
    'MONITOR_UPDATE_PUBLIC_KEY_BASE64',
    defaultValue: '',
  );

  String cellData = "اضغط لقراءة الإشارة";
  String? signalErrorMessage;
  String updateStatus = "";

  String? pendingApkPath;
  String? pendingVersion;
  String? pendingDownloadUrl;
  String? pendingSha256;
  String pendingReleaseTitle = 'تحديث جديد لبرنامج مراقب شبكات العراق';
  List<String> pendingReleaseNotes = <String>[];
  bool updateDialogShown = false;
  bool updateNoticeShown = false;
  Timer? updateCheckTimer;

  bool checkingForUpdates = false;
  bool downloadingUpdate = false;
  final ValueNotifier<String> updateProgressMessage = ValueNotifier<String>('');
  bool isReadingSignal = false;
  final _servingCellReadGate = ServingCellReadGate();
  bool autoRefresh = false;
  Timer? signalTimer;
  final List<int> signalHistory = <int>[];
  final List<Map<String, dynamic>> readingHistory = <Map<String, dynamic>>[];
  SignalHistoryWindow selectedHistoryWindow = SignalHistoryWindow.all;
  final MapController mapController = MapController();
  // Map focus may show a saved reading; it is never a live GPS fix.
  LatLng? currentPosition;
  LatLng? latestActualGpsPosition;
  DateTime? latestActualGpsAt;
  Timer? _towerGpsExpiryTimer;
  LatLng? get freshActualGpsPosition =>
      isTowerGpsFresh(latestActualGpsAt, DateTime.now()) ? latestActualGpsPosition : null;
  DateTime? lastGpsSampleAt;
  final _gpsAcquisitionPolicy = GpsAcquisitionPolicy();
  Future<bool>? _gpsReadInFlight;
  bool _locatingMapGps = false;
  int? latestRsrp, latestRsrq, latestRssi, latestEnbId;
  double? latestSinr;
  List<RegisteredRadioReading> _latestVerifiedRadioReadings = const [];
  String? latestBand;
  final _towerCellGuard = ServingCellLookupGuard();
  Map<String, dynamic>? latestCellSnapshot;
  VerifiedLookupObservation? _lastVerifiedLookupObservation;
  int? _lastTowerObservationSubscription;
  int? _lastTowerObservationNanos;
  bool _ordinaryTowerScopeUnconfirmed = false;
  Map<String, dynamic>? connectedTowerVerifiedSnapshot;
  LatLng? connectedTowerPosition;
  double? get connectedTowerDistanceMeters =>
      approximateTowerDistance(freshActualGpsPosition, connectedTowerPosition);
  int? connectedTowerRangeMeters;
  int? connectedTowerSamples;
  bool locatingConnectedTower = false;
  String towerLookupStatus = '';
  List<Map<String, dynamic>> simCards = <Map<String, dynamic>>[];
  final List<double> sinrHistory = <double>[];
  bool scanningWifi = false;
  String wifiScanStatus = '';
  List<Map<String, dynamic>> wifiNetworks = <Map<String, dynamic>>[];
  ConnectedWifiInfo? connectedWifiInfo;
  bool refreshingConnectedWifi = false;
  String connectedWifiError = '';
  List<Map<String, dynamic>> neighborCells = <Map<String, dynamic>>[];
  String signalUpdatedAt = 'لم تُقرأ الإشارة بعد';
  int selectedTab = 0;
  int? _lastAlertSubscription;
  int? _lastAlertSampleNanos;
  String? lastObservedCellId;
  String? lastObservedNetworkType;
  final rsrpAlertTracker = RsrpAlertTracker();
  DateTime? lastNetworkAlertAt;
  final TextEditingController channelInput = TextEditingController();
  final TextEditingController distanceInput = TextEditingController();
  final TextEditingController frequencyInput = TextEditingController();
  int channelCalculatorMode = 0;
  int lteChannelDirection = 0;
  String channelResult = '';
  String pathLossResult = '';
  bool testingTcpLatency = false;
  String tcpLatencyResult = '';
  List<TcpEndpointResult> tcpEndpointResults = <TcpEndpointResult>[];
  bool testingUdpDnsDiagnostics = false;
  double udpDnsDiagnosticsProgress = 0;
  String udpDnsDiagnosticsStatus = '';
  List<UdpDnsEndpointResult> udpDnsEndpointResults = <UdpDnsEndpointResult>[];
  UdpDnsDiagnosticsService? udpDnsDiagnosticsService;
  InternetSpeedTestProfile selectedInternetSpeedProfile = InternetSpeedTestProfile.standard;
  InternetSpeedTestService? internetSpeedTestService;
  bool testingInternetSpeed = false;
  double internetSpeedProgress = 0;
  String internetSpeedStatus = '';
  InternetSpeedTestResult? internetSpeedResult;
  bool showHeatmap = false;
  bool showDriveTest = true;
  int mapStyleIndex = 0;

  bool get isDark => Theme.of(context).brightness == Brightness.dark;
  Color get accentColor => AppPreferences.accentColors[AppPreferences.accentIndex.value];
  Color get panelColor => isDark ? const Color(0xFF0D2038) : Colors.white;
  Color get subPanelColor => isDark ? const Color(0xFF07182B) : const Color(0xFFF1F5F9);
  Color get primaryTextColor => Theme.of(context).colorScheme.onSurface;
  Color get mutedTextColor => Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.68);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppPreferences.networkAlertsEnabled.addListener(rsrpAlertTracker.reset);
    AppPreferences.networkAlertRsrpThreshold.addListener(rsrpAlertTracker.reset);
    _loadReadingHistory();
    if (AppPreferences.english.value) {
      cellData = 'Tap to read signal';
      signalUpdatedAt = 'Signal not read yet';
      pendingReleaseTitle = 'New Iraq Network Monitor update';
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        checkForUpdates();
        _requestUpdateNotificationPermission();
      }
    });
    updateCheckTimer = Timer.periodic(const Duration(hours: 6), (_) {
      if (mounted) checkForUpdates();
    });
  }

  Future<void> _requestUpdateNotificationPermission() async {
    if (!Platform.isAndroid) return;
    try {
      final savedSettings = await AppPreferences._readSettings();
      if (savedSettings['updateNotificationPermissionPrompted'] == true) return;

      final permission = await Permission.notification.status;
      if (permission.isDenied) {
        await Permission.notification.request();
      }
      await AppPreferences._save('updateNotificationPermissionPrompted', true);
    } catch (_) {
      // Background update checks still work; Android settings can enable notifications later.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) rsrpAlertTracker.reset();
    if (state == AppLifecycleState.resumed && mounted) checkForUpdates();
  }

  Future<File> _historyFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/signal-history.json');
  }

  Future<void> _loadReadingHistory() async {
    try {
      final file = await _historyFile();
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is List) {
        final records = decoded.whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item)).toList();
        if (!mounted) return;
        setState(() {
          readingHistory
            ..clear()
            ..addAll(records.take(200));
          currentPosition ??= readingHistory.isNotEmpty &&
                  readingHistory.first['latitude'] is num &&
                  readingHistory.first['longitude'] is num
              ? LatLng(
                  (readingHistory.first['latitude'] as num).toDouble(),
                  (readingHistory.first['longitude'] as num).toDouble(),
                )
              : null;
          latestRsrp = readingHistory.isNotEmpty
              ? (readingHistory.first['rsrp'] as num?)?.toInt() : null;
          latestRssi = readingHistory.isNotEmpty
              ? (readingHistory.first['rssi'] as num?)?.toInt() : null;
          latestEnbId = readingHistory.isNotEmpty
              ? (readingHistory.first['enbId'] as num?)?.toInt() : null;
          latestBand = null; // Neither restored history nor stale readings are a current band.
          latestRsrq = readingHistory.isNotEmpty
              ? (readingHistory.first['rsrq'] as num?)?.toInt() : null;
          latestSinr = readingHistory.isNotEmpty
              ? (readingHistory.first['sinr'] as num?)?.toDouble() : null;
          signalHistory
            ..clear()
            ..addAll(readingHistory.take(30).toList().reversed
                .map((item) => item['rsrp'])
                .whereType<num>()
                .map((value) => value.toInt())
                .toList()
                .take(30));
          sinrHistory
            ..clear()
            ..addAll(readingHistory.take(30).toList().reversed
                .map((item) => item['sinr'])
                .whereType<num>()
                .map((value) => value.toDouble())
                .toList()
                .take(30));
          if (readingHistory.isNotEmpty) {
            final latest = readingHistory.first;
            // Historical records never initialize a live handover alert baseline.
            lastObservedCellId = null;
            lastObservedNetworkType = null;
            cellData = _formatCellSummary(latest);
            signalUpdatedAt = _formatReadingTime(latest['time']);
            final savedNeighbors = latest['neighbors'];
            if (savedNeighbors is List) {
              neighborCells = savedNeighbors.whereType<Map>()
                  .map((item) => Map<String, dynamic>.from(item)).toList();
            }
            final savedSims = latest['simCards'];
            if (savedSims is List) {
              simCards = savedSims.whereType<Map>()
                  .map((item) => Map<String, dynamic>.from(item)).toList();
            }
          }
        });
      }
    } catch (_) {
      // A damaged history file must never prevent signal monitoring.
    }
  }

  void _recordActualGps(Position position) {
    final previousFix = latestActualGpsAt;
    if (previousFix != null && isTowerGpsFresh(previousFix, DateTime.now()) &&
        position.timestamp.isBefore(previousFix)) return;
    final point = LatLng(position.latitude, position.longitude);
    currentPosition = point;
    latestActualGpsPosition = point;
    latestActualGpsAt = position.timestamp;
    _towerGpsExpiryTimer?.cancel();
    final fixAt = latestActualGpsAt!;
    final remaining = towerGpsMaximumAge - DateTime.now().difference(fixAt);
    if (remaining > Duration.zero && isTowerGpsFresh(fixAt, DateTime.now())) {
      _towerGpsExpiryTimer = Timer(remaining, () {
        if (mounted && latestActualGpsAt == fixAt) setState(() {});
      });
    }
  }

  Future<void> _saveSignalReading(
    Map<String, dynamic> data,
    int? rsrp,
    int? rsrq,
    double? sinr,
    List<Map<String, dynamic>> neighbors,
    List<Map<String, dynamic>> sims,
    DateTime sampleReceivedAt,
  ) async {
    // Expiry of a current fix, not a fixed one-minute interval, determines
    // whether another automatic acquisition is needed.
    final previousFixAt = latestActualGpsAt;
    await _acquireActualGps();
    if (!mounted) return;
    final fix = freshActualGpsPosition;
    if (fix != null && latestActualGpsAt != previousFixAt) {
      try { mapController.move(fix, 14); } catch (_) { /* Map not open. */ }
    }
    // Cached modem values and GPS are independent clocks. An unknown or
    // expired radio sample must not be placed on a newly acquired GPS fix.
    final sampleAge = data['sampleAgeMillis'];
    final sampleAt = sampleAge is int && sampleAge >= 0 && sampleAge <= 30000
        ? sampleReceivedAt.subtract(Duration(milliseconds: sampleAge)) : null;
    final gpsAt = latestActualGpsAt;
    final hasPairedFix = fix != null && sampleAt != null && gpsAt != null &&
        isTowerGpsFresh(sampleAt, DateTime.now()) &&
        gpsAt.difference(sampleAt).abs() <= towerGpsMaximumAge;
    final latitude = hasPairedFix ? fix.latitude : null;
    final longitude = hasPairedFix ? fix.longitude : null;

    final record = <String, dynamic>{
      'time': DateTime.now().toIso8601String(),
      'dataSubscriptionVerified': data['dataSubscriptionVerified'] == true,
      'subscriptionId': data['dataSubscriptionVerified'] == true ? data['subscriptionId'] : null,
      'sampleAgeMillis': data['sampleAgeMillis'],
      'sampleTime': sampleAt?.toIso8601String(),
      'gpsTime': hasPairedFix ? gpsAt.toIso8601String() : null,
      'carrier': data['carrier']?.toString() ?? '',
      'network': data['networkType']?.toString() ?? '',
      'radioTech': data['radioTech']?.toString() ?? data['networkType']?.toString() ?? '',
      'cellId': data['cellId'],
      'mcc': data['mcc'],
      'mnc': data['mnc'],
      'pci': data['pci'],
      'tac': data['tac'],
      'enbId': data['enbId'],
      'band': data['band'],
      'rssi': data['rssi'],
      'arfcn': data['arfcn'],
      'earfcn': data['earfcn'],
      'channel': data['arfcn'] ?? data['earfcn'],
      'neighbors': neighbors.map((item) => Map<String, dynamic>.from(item)).toList(),
      'simCards': sims.map((item) => Map<String, dynamic>.from(item)).toList(),
      'rsrp': rsrp,
      'rsrq': rsrq,
      'sinr': sinr,
      'latitude': latitude,
      'longitude': longitude,
    };
    readingHistory.insert(0, record);
    if (readingHistory.length > 200) {
      readingHistory.removeRange(200, readingHistory.length);
    }
    try {
      final file = await _historyFile();
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(jsonEncode(readingHistory), flush: true);
      if (await file.exists()) await file.delete();
      await temporary.rename(file.path);
    } catch (_) {
      // Keep live readings working even if local storage is unavailable.
    }
    if (mounted) setState(() {});
  }

  String _formatReadingTime(dynamic value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '');
    if (parsed == null) return value?.toString() ?? '—';
    final local = parsed.toLocal();
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  Future<void> showReadingHistory() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF102B3D),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * 0.78,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(children: [
                  Expanded(child: Text(
                    tr('سجل قراءات الشبكة', 'Signal history'),
                    style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold),
                  )),
                  IconButton(
                    tooltip: tr('نسخ السجل', 'Copy history'),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: const JsonEncoder.withIndent('  ').convert(readingHistory)));
                      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(tr('تم نسخ السجل', 'History copied'))),
                      );
                    },
                    icon: const Icon(Icons.copy, color: Colors.white),
                  ),
                ]),
                Text(
                  tr('يُحفظ آخر 200 قياس على هذا الجهاز', 'Last 200 readings are stored on this device'),
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: readingHistory.isEmpty
                      ? Center(child: Text(tr('لا توجد قراءات محفوظة بعد', 'No saved readings yet'), style: const TextStyle(color: Colors.white70)))
                      : ListView.separated(
                          itemCount: readingHistory.length,
                          separatorBuilder: (_, __) => const Divider(color: Colors.white12),
                          itemBuilder: (_, index) {
                            final item = readingHistory[index];
                            final radio = item['radioTech']?.toString() ?? item['network']?.toString() ?? '—';
                            final isNr = radio.contains('NR') || radio.contains('5G');
                            final channelLabel = isNr ? 'NR-ARFCN' : 'EARFCN';
                            final channel = item['channel'] ?? item['arfcn'] ?? item['earfcn'] ?? '—';
                            final cellLabel = isNr ? 'NCI' : 'Cell ID';
                            final signalLabel = isNr ? 'SS-RSRP' : 'RSRP';
                            final coords = item['latitude'] is num && item['longitude'] is num
                                ? '${(item['latitude'] as num).toStringAsFixed(5)}, ${(item['longitude'] as num).toStringAsFixed(5)}'
                                : tr('غير متاح', 'unavailable');
                            return ListTile(
                              dense: true,
                              leading: const Icon(Icons.cell_tower, color: Color(0xFF22D3EE)),
                              title: Text('${item['carrier'] ?? '—'} · $radio',
                                  style: const TextStyle(color: Colors.white)),
                              subtitle: Text(
                                '${_formatReadingTime(item['time'])}\n$cellLabel: ${item['cellId'] ?? '—'} · PCI: ${item['pci'] ?? '—'} · $channelLabel: $channel\n$signalLabel: ${item['rsrp'] ?? '—'} dBm · GPS: $coords\n${item['dataSubscriptionVerified'] == true ? tr('شريحة البيانات مؤكدة عند القراءة', 'Data SIM verified at reading') : tr('شريحة القراءة غير مؤكدة', 'Reading SIM unverified')}',
                                style: const TextStyle(color: Colors.white70, fontSize: 11),
                              ),
                              isThreeLine: true,
                              trailing: item['latitude'] is num && item['longitude'] is num
                                  ? IconButton(
                                      icon: const Icon(Icons.location_on, color: Colors.orangeAccent),
                                      onPressed: () {
                                        Navigator.pop(sheetContext);
                                        final point = LatLng(
                                          (item['latitude'] as num).toDouble(),
                                          (item['longitude'] as num).toDouble(),
                                        );
                                        setState(() => currentPosition = point);
                                        mapController.move(point, 15);
                                      },
                                    )
                                  : null,
                            );
                          },
                        ),
                ),
                if (readingHistory.isNotEmpty)
                  TextButton.icon(
                    onPressed: () async {
                      readingHistory.clear();
                      signalHistory.clear();
                      sinrHistory.clear();
                      final file = await _historyFile();
                      if (await file.exists()) await file.delete();
                      if (mounted) {
                        setState(() {});
                        Navigator.pop(sheetContext);
                      }
                    },
                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                    label: Text(tr('مسح السجل المحفوظ', 'Clear saved history'),
                        style: const TextStyle(color: Colors.redAccent)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void setUpdateStatus(String value) {
    if (!mounted) return;
    setState(() => updateStatus = value);
    updateProgressMessage.value = value;
  }

  void showDownloadProgressDialog() {
    updateProgressMessage.value = updateStatus;
    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: const Color(0xFF102B3D),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          content: ValueListenableBuilder<String>(
            valueListenable: updateProgressMessage,
            builder: (context, message, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(color: Color(0xFF22D3EE)),
                const SizedBox(height: 18),
                Text(
                  tr('تنزيل تحديث مراقب شبكات العراق', 'Downloading Iraq Network Monitor'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Text(
                  message.isEmpty ? tr('يُرجى إبقاء التطبيق مفتوحاً أثناء التنزيل', 'Keep the app open while the update downloads') : message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 8),
                Text(
                  tr('لا تغلق التطبيق حتى يكتمل التحقق من الملف', 'Do not close the app until file verification completes'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ),
    ));
  }

  void hideDownloadProgressDialog() {
    if (mounted && Navigator.of(context, rootNavigator: true).canPop()) {
      Navigator.of(context, rootNavigator: true).pop();
    }
  }

  String shortError(Object error) {
    return error.toString().replaceFirst('Exception: ', '');
  }

  int compareVersions(String a, String b) {
    // Compare semantic version and Android build number (for example 1.0.2+3).
    List<int> versionParts(String value) {
      final core = value.trim().split('+').first.split('-').first;
      return core.split('.').map((part) => int.tryParse(part) ?? 0).toList();
    }

    int buildPart(String value) {
      final pieces = value.trim().split('+');
      if (pieces.length < 2) return 0;
      return int.tryParse(pieces.last.split('-').first) ?? 0;
    }

    final aa = versionParts(a);
    final bb = versionParts(b);
    final length = aa.length > bb.length ? aa.length : bb.length;

    for (var i = 0; i < length; i++) {
      final x = i < aa.length ? aa[i] : 0;
      final y = i < bb.length ? bb[i] : 0;
      if (x > y) return 1;
      if (x < y) return -1;
    }

    final aBuild = buildPart(a);
    final bBuild = buildPart(b);
    if (aBuild > bBuild) return 1;
    if (aBuild < bBuild) return -1;
    return 0;
  }

  Future<String> calculateSha256(File file) async {
    return (await sha256.bind(file.openRead()).first).toString();
  }

  Future<List<int>> _fetchUpdatePayload(
    Uri uri, {
    required int maxBytes,
    required String label,
  }) async {
    final client = http.Client();
    try {
      final request = http.Request('GET', uri)
        ..followRedirects = false
        ..maxRedirects = 0
        ..headers['Cache-Control'] = 'no-cache, no-store, max-age=0'
        ..headers['Accept-Encoding'] = 'identity';
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 25));
      if (response.statusCode != 200 || response.request?.url != uri) {
        throw Exception(tr(
          'رفض خادم التحديث أو أعاد توجيه الطلب',
          '$label request was rejected or redirected',
        ));
      }
      final declaredLength = response.contentLength;
      if (declaredLength != null && declaredLength > maxBytes) {
        throw Exception(tr(
          'حجم بيانات التحديث أكبر من الحد المسموح',
          '$label exceeds the allowed size',
        ));
      }
      final bytes = <int>[];
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 25),
      )) {
        if (bytes.length + chunk.length > maxBytes) {
          throw Exception(tr(
            'حجم بيانات التحديث أكبر من الحد المسموح',
            '$label exceeds the allowed size',
          ));
        }
        bytes.addAll(chunk);
      }
      if (bytes.isEmpty) {
        throw Exception(tr('بيانات التحديث فارغة', '$label is empty'));
      }
      return bytes;
    } finally {
      client.close();
    }
  }

  Future<void> checkForUpdates({bool showPrompt = false}) async {
    if (!mounted || checkingForUpdates) return;
    setState(() => checkingForUpdates = true);
    try {
      final updateManifestUri = Uri.parse(versionUrl);
      if (updateManifestUri.scheme != 'https' ||
          updateManifestUri.host.toLowerCase() != 'mahmoudaljuorany.store' ||
          updateManifestUri.port != 443 ||
          updateManifestUri.userInfo.isNotEmpty ||
          updateManifestUri.hasFragment) {
        throw Exception(tr('عنوان خادم التحديث غير موثوق', 'Untrusted update manifest endpoint'));
      }

      if (manifestPublicKeyBase64.isEmpty) {
        throw Exception(tr(
          'مفتاح التحقق من تحديثات التطبيق غير مهيأ',
          'The update verification key is not configured',
        ));
      }
      final manifestBytes = await _fetchUpdatePayload(
        updateManifestUri,
        maxBytes: UpdateManifestVerifier.maxManifestBytes,
        label: tr('ملف بيانات التحديث', 'Update manifest'),
      );
      final signatureUri = updateManifestUri.replace(
        path: '${updateManifestUri.path}.sig',
      );
      final signatureBytes = await _fetchUpdatePayload(
        signatureUri,
        maxBytes: 256,
        label: tr('توقيع التحديث', 'Update signature'),
      );
      final decoded = await UpdateManifestVerifier.verify(
        manifestBytes: manifestBytes,
        signatureBase64: utf8.decode(signatureBytes).trim(),
        publicKeyBase64: manifestPublicKeyBase64,
      );
      if (decoded['application_id'] != 'com.example.abrj_iraq' ||
          decoded['platform'] != 'android') {
        throw Exception(tr(
          'ملف التحديث لا يخص هذا التطبيق',
          'Update manifest is for a different application',
        ));
      }

      final latestVersion = decoded['latest_version']?.toString().trim() ?? '';
      if (!RegExp(r'^\d+\.\d+\.\d+\+\d+$').hasMatch(latestVersion)) {
        throw Exception(tr('رقم الإصدار غير صالح', 'Invalid release version'));
      }
      final packageInfo = await PackageInfo.fromPlatform();
      final currentVersion = '${packageInfo.version}+${packageInfo.buildNumber}';
      if (compareVersions(latestVersion, currentVersion) <= 0) {
        if (mounted) setUpdateStatus(tr('التطبيق محدث', 'App is up to date'));
        return;
      }

      final downloadUrl = decoded['download_url']?.toString() ?? '';
      final downloadUri = Uri.tryParse(downloadUrl);
      if (downloadUri == null ||
          downloadUri.scheme != 'https' ||
          downloadUri.host.toLowerCase() != 'mahmoudaljuorany.store' ||
          downloadUri.port != 443 ||
          downloadUri.userInfo.isNotEmpty ||
          downloadUri.hasQuery ||
          downloadUri.hasFragment ||
          downloadUri.pathSegments.length != 3 ||
          downloadUri.pathSegments[0] != 'updates' ||
          downloadUri.pathSegments[1] != 'iraq-network-monitor' ||
          !downloadUri.pathSegments[2].startsWith('iraq-network-monitor-') ||
          !downloadUri.pathSegments[2].endsWith('.apk')) {
        throw Exception(tr('رابط التحديث غير موثوق أو غير صالح', 'Untrusted or invalid update URL'));
      }
      final checksumValue = decoded['sha256'] ?? decoded['sha256_checksum'];
      if (checksumValue == null || checksumValue.toString().trim().isEmpty) {
        throw Exception(tr('التحديث مرفوض: بصمة SHA256 غير موجودة', 'Update rejected: SHA256 checksum is missing'));
      }
      final expectedHash = checksumValue.toString().trim().toLowerCase();
      if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(expectedHash)) {
        throw Exception(tr('بصمة SHA256 غير صحيحة', 'Invalid SHA256 checksum'));
      }

      pendingVersion = latestVersion;
      pendingDownloadUrl = downloadUri.toString();
      pendingSha256 = expectedHash;
      pendingApkPath = null;
      pendingReleaseTitle =
          decoded['release_title']?.toString().trim().isNotEmpty == true
              ? decoded['release_title'].toString().trim()
              : tr('تحديث جديد لبرنامج مراقب شبكات العراق', 'New Iraq Network Monitor update');
      pendingReleaseNotes = _readReleaseNotes(decoded['release_notes']);
      if (pendingReleaseNotes.isEmpty) await _loadReleaseNotes(latestVersion);

      final supportDirectory = await getApplicationSupportDirectory();
      final updatesDirectory = Directory('${supportDirectory.path}/updates');
      await updatesDirectory.create(recursive: true);
      final safeVersion = latestVersion.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
      final apkFile = File('${updatesDirectory.path}/app-release-$safeVersion.apk');
      final metadataFile = File('${apkFile.path}.json');

      if (await apkFile.exists() && await metadataFile.exists()) {
        try {
          final metadata = jsonDecode(await metadataFile.readAsString());
          final localHash = await calculateSha256(apkFile);
          final valid = metadata is Map &&
              metadata['version'] == latestVersion &&
              metadata['url'] == downloadUri.toString() &&
              metadata['sha256'] == localHash &&
              expectedHash == localHash;
          if (valid) pendingApkPath = apkFile.path;
        } catch (_) {
          pendingApkPath = null;
        }
      }

      if (!mounted) return;
      setUpdateStatus(pendingApkPath == null
          ? tr('يتوفر تحديث جديد $latestVersion', 'Update $latestVersion is available')
          : tr('التحديث $latestVersion جاهز للتثبيت', 'Update $latestVersion is ready to install'));
      if (showPrompt) {
        await showUpdateDialog();
      } else if (!updateNoticeShown && mounted) {
        // Show the signed release notes and the download/install action directly
        // when a new version is found. Keep it to once per app session so that
        // periodic checks and app-resume events do not repeatedly interrupt users.
        updateNoticeShown = true;
        await showUpdateDialog();
      }
    } catch (e) {
      setUpdateStatus(tr('تعذر فحص التحديث: ${shortError(e)}', 'Could not check for updates: ${shortError(e)}'));
    } finally {
      if (mounted) setState(() => checkingForUpdates = false);
    }
  }

  List<String> _readReleaseNotes(dynamic value) {
    if (value is List) {
      return value.map((item) => item.toString().trim())
          .where((item) => item.isNotEmpty).toList();
    }
    if (value is String && value.trim().isNotEmpty) {
      return value.split(RegExp(r'[\r\n]+'))
          .map((item) => item.replaceFirst(RegExp(r'^[•\-*]\s*'), '').trim())
          .where((item) => item.isNotEmpty).toList();
    }
    return <String>[];
  }

  Future<void> _loadReleaseNotes(String version) async {
    try {
      final uri = Uri.https(
        'mahmoudaljuorany.store',
        '/updates/iraq-network-monitor/release_notes.json',
      );
      const maxReleaseNotesBytes = 64 * 1024;
      final client = http.Client();
      late final List<int> responseBytes;
      try {
        final request = http.Request('GET', uri)
          ..followRedirects = false
          ..maxRedirects = 0
          ..headers['Cache-Control'] = 'no-cache'
          ..headers['Accept-Encoding'] = 'identity';
        final response = await client
            .send(request)
            .timeout(const Duration(seconds: 12));
        if (response.statusCode != 200 || response.request?.url != uri) return;
        final declaredLength = response.contentLength;
        if (declaredLength != null &&
            declaredLength > maxReleaseNotesBytes) {
          return;
        }

        final receivedBytes = <int>[];
        await for (final chunk in response.stream
            .timeout(const Duration(seconds: 12))) {
          if (receivedBytes.length + chunk.length > maxReleaseNotesBytes) {
            return;
          }
          receivedBytes.addAll(chunk);
        }
        responseBytes = receivedBytes;
      } finally {
        client.close();
      }

      final decoded = jsonDecode(utf8.decode(responseBytes));
      if (decoded is! Map<String, dynamic>) return;

      // Accept both the current release_notes.json schema and the older schema.
      final releaseVersion =
          (decoded['latest_version'] ?? decoded['version'])?.toString();
      if (releaseVersion != version) return;

      final english = AppPreferences.english.value;
      final notesValue = english
          ? (decoded['notes_en'] ?? decoded['notes'] ?? decoded['notes_ar'])
          : (decoded['notes_ar'] ?? decoded['notes'] ?? decoded['notes_en']);
      final notes = _readReleaseNotes(notesValue);
      if (notes.isNotEmpty) {
        final titleValue = english
            ? (decoded['title_en'] ?? decoded['title'])
            : (decoded['title_ar'] ?? decoded['title']);
        if (titleValue is String && titleValue.trim().isNotEmpty) {
          pendingReleaseTitle = titleValue.trim();
        }
        pendingReleaseNotes = notes;
      }
    } catch (_) {
      // The update can proceed even if the optional changelog is unavailable.
    }
  }

  Future<void> showUpdateDialog() async {
    if (!mounted || updateDialogShown || pendingVersion == null) return;
    updateDialogShown = true;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        final isDownloaded = pendingApkPath != null;
        return Dialog(
          backgroundColor: const Color(0xFF102B3D),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: const BorderSide(color: Color(0xFF24516C)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.system_update_alt, color: Colors.lightBlueAccent, size: 48),
                  const SizedBox(height: 12),
                  Text(
                    pendingReleaseTitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(tr('الإصدار $pendingVersion متوفر الآن', 'Version $pendingVersion is available'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.lightBlueAccent, fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 18),
                  Text(tr('جديد في هذا التحديث', "What's new"),
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  ...((pendingReleaseNotes.isEmpty
                      ? <String>[tr('تحسينات عامة وإصلاحات لرفع استقرار التطبيق.', 'General improvements and stability fixes.')]
                      : pendingReleaseNotes).map((note) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.check_circle, color: Colors.greenAccent, size: 18),
                            const SizedBox(width: 8),
                            Expanded(child: Text(note, style: const TextStyle(color: Colors.white70, height: 1.4))),
                          ],
                        ),
                      ))),
                  const SizedBox(height: 18),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.lightBlueAccent,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: () {
                      Navigator.of(dialogContext).pop();
                      if (isDownloaded) {
                        installPendingUpdate();
                      } else {
                        downloadPendingUpdate();
                      }
                    },
                    icon: Icon(isDownloaded ? Icons.install_mobile : Icons.download),
                    label: Text(isDownloaded ? tr('تثبيت التحديث الآن', 'Install update now') : tr('تنزيل وتحديث الآن', 'Download and update'),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: Text(tr('لاحقاً', 'Later'), style: TextStyle(color: Colors.white70)),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    updateDialogShown = false;
  }

  Future<void> downloadPendingUpdate() async {
    final version = pendingVersion;
    final url = pendingDownloadUrl;
    final expectedHash = pendingSha256;
    if (version == null || url == null || expectedHash == null || downloadingUpdate) return;

    downloadingUpdate = true;
    try {
      final supportDirectory = await getApplicationSupportDirectory();
      final updatesDirectory = Directory('${supportDirectory.path}/updates');
      await updatesDirectory.create(recursive: true);
      final safeVersion = version.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
      final apkFile = File('${updatesDirectory.path}/app-release-$safeVersion.apk');
      final metadataFile = File('${apkFile.path}.json');
      final temporaryFile = File('${apkFile.path}.part');
      if (await apkFile.exists()) await apkFile.delete();
      if (await metadataFile.exists()) await metadataFile.delete();

      setUpdateStatus(tr('يتم تجهيز تنزيل التحديث...', 'Preparing update download...'));
      showDownloadProgressDialog();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      await downloadUpdate(Uri.parse(url), apkFile, metadataFile,
          temporaryFile, version, expectedHash);

      if (mounted) {
        hideDownloadProgressDialog();
        setUpdateStatus(tr('اكتمل التنزيل والتحقق من سلامة التحديث', 'Update downloaded and verified'));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('تم تنزيل التحديث والتحقق منه. جارٍ فتح مثبت أندرويد...', 'Update verified. Opening Android installer...'))),
        );
        await installPendingUpdate();
      }
    } catch (e) {
      if (mounted) {
        hideDownloadProgressDialog();
        final message = tr(
          'فشل تنزيل التحديث: ${shortError(e)}',
          'Update download failed: ${shortError(e)}',
        );
        setUpdateStatus(message);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message), duration: const Duration(seconds: 10)),
        );
      }
    } finally {
      downloadingUpdate = false;
    }
  }

  Future<void> downloadUpdate(
    Uri url,
    File apkFile,
    File metadataFile,
    File temporaryFile,
    String version,
    String expectedHash,
  ) async {
    const maxApkBytes = 256 * 1024 * 1024;
    final client = http.Client();
    int? totalBytes;

    try {
      // Keep the partial file after transient network errors so the next
      // attempt (or a later user retry) can continue with an HTTP Range request.
      for (var attempt = 1; attempt <= 5; attempt++) {
        var existingBytes =
            await temporaryFile.exists() ? await temporaryFile.length() : 0;
        if (existingBytes > maxApkBytes) {
          await temporaryFile.delete();
          existingBytes = 0;
        }
        final request = http.Request('GET', url);
        // Never follow redirects: the APK must come directly from the allowlisted host.
        request.followRedirects = false;
        request.maxRedirects = 0;
        request.headers['Accept-Encoding'] = 'identity';
        request.headers['Cache-Control'] = 'no-cache';
        if (existingBytes > 0) {
          request.headers['Range'] = 'bytes=$existingBytes-';
        }

        try {
          final response =
              await client.send(request).timeout(const Duration(seconds: 45));

          if (response.statusCode == 206) {
            final contentRange =
                response.headers[HttpHeaders.contentRangeHeader] ?? '';
            final match = RegExp(
              r'^bytes\s+(\d+)-(\d+)/(\d+)$',
              caseSensitive: false,
            ).firstMatch(contentRange.trim());
            if (match == null) {
              throw Exception('Invalid Content-Range: $contentRange');
            }
            final rangeStart = int.parse(match.group(1)!);
            final rangeEnd = int.parse(match.group(2)!);
            final declaredTotalBytes = int.parse(match.group(3)!);
            if (declaredTotalBytes > maxApkBytes) {
              throw const _UpdateSizeLimitException();
            }
            totalBytes = declaredTotalBytes;
            if (rangeStart != existingBytes ||
                rangeEnd < rangeStart ||
                totalBytes <= 0 ||
                rangeEnd >= totalBytes) {
              throw Exception('Unexpected Content-Range: $contentRange');
            }
            final expectedChunkLength = rangeEnd - rangeStart + 1;
            if (response.contentLength != null &&
                response.contentLength != expectedChunkLength) {
              throw Exception('Partial response length does not match Content-Range');
            }
          } else if (response.statusCode == 200) {
            // The server does not support ranges (or ignored the range).
            // Restart safely instead of appending a duplicate full APK.
            existingBytes = 0;
            totalBytes = response.contentLength;
            if (totalBytes != null && totalBytes > maxApkBytes) {
              throw const _UpdateSizeLimitException();
            }
          } else {
            throw Exception('APK download failed: HTTP ${response.statusCode}');
          }

          final sink = temporaryFile.openWrite(
            mode: existingBytes > 0 ? FileMode.append : FileMode.write,
          );
          var attemptBytes = 0;
          try {
            await for (final chunk
                in response.stream.timeout(const Duration(seconds: 75))) {
              final nextBytes = existingBytes + attemptBytes + chunk.length;
              if (nextBytes > maxApkBytes) {
                throw const _UpdateSizeLimitException();
              }
              sink.add(chunk);
              attemptBytes += chunk.length;
              final currentBytes = existingBytes + attemptBytes;
              if (totalBytes != null && totalBytes > 0) {
                final percent =
                    (currentBytes * 100 / totalBytes).clamp(0, 100);
                setUpdateStatus(formatUpdateDownloadPercentLabel(
                  percent: percent,
                  attempt: attempt,
                  english: isEnglish,
                ));
              } else {
                final mb = (currentBytes / 1024 / 1024).toStringAsFixed(1);
                setUpdateStatus(
                  tr('جاري التنزيل: $mb MB', 'Downloading: $mb MB'),
                );
              }
            }
            await sink.flush();
          } finally {
            await sink.close();
          }

          final currentLength = await temporaryFile.length();
          if (totalBytes != null && currentLength != totalBytes) {
            throw Exception('Connection ended before the APK was complete');
          }
          if (currentLength == 0) {
            throw Exception('The update file is empty');
          }
          // A clean EOF with no Content-Length is allowed; SHA-256 below
          // remains the authoritative completeness/integrity check.
          break;
        } on _UpdateSizeLimitException {
          if (await temporaryFile.exists()) await temporaryFile.delete();
          throw Exception(tr(
            'تم رفض ملف التحديث لأن حجمه يتجاوز 256 ميغابايت.',
            'The update APK was rejected because it exceeds 256 MB.',
          ));
        } catch (error) {
          if (attempt == 5) {
            throw Exception(
              tr(
                'فشل التنزيل بعد $attempt محاولات. السبب: ${shortError(error)}',
                'Download failed after $attempt attempts. Reason: ${shortError(error)}',
              ),
            );
          }
          setUpdateStatus(
            tr(
              'انقطع الاتصال؛ إعادة المحاولة واستكمال التنزيل ($attempt/5)...',
              'Connection interrupted; retrying download ($attempt/5)...',
            ),
          );
          await Future<void>.delayed(
            Duration(seconds: attempt * 2),
          );
        }
      }

      setUpdateStatus(tr(
        'جاري التحقق من سلامة ملف التحديث...',
        'Verifying update file integrity...',
      ));
      final actualHash = await calculateSha256(temporaryFile);
      if (actualHash != expectedHash) {
        // A complete transfer with a mismatched digest must never be installed.
        await temporaryFile.delete();
        throw Exception(tr(
          'فشل التحقق من SHA256؛ أُعيد ضبط التنزيل لحماية التطبيق.',
          'SHA256 verification failed; download was reset for safety.',
        ));
      }

      if (await apkFile.exists()) await apkFile.delete();
      await temporaryFile.rename(apkFile.path);

      final metadataTemporary = File('${metadataFile.path}.tmp');
      await metadataTemporary.writeAsString(
        jsonEncode({
          'version': version,
          'url': url.toString(),
          'sha256': actualHash,
        }),
        flush: true,
      );
      if (await metadataFile.exists()) await metadataFile.delete();
      await metadataTemporary.rename(metadataFile.path);

      if (!mounted) return;
      setState(() {
        pendingApkPath = apkFile.path;
        pendingVersion = version;
        updateStatus =
            tr('التحديث محفوظ وجاهز للتثبيت', 'Update saved and ready to install');
      });
    } catch (_) {
      // Preserve .part for safe Range-based continuation on the next retry.
      rethrow;
    } finally {
      client.close();
    }
  }

  Future<void> installPendingUpdate() async {
    final path = pendingApkPath;

    if (path == null) return;

    try {
      final result = await platform.invokeMethod<String>(
        'installUpdateApk',
        {'path': path},
      );

      if (result == 'permission_required') {
        setUpdateStatus(
          tr('اسمح بتثبيت التطبيقات من هذا المصدر، ثم اضغط تثبيت التحديث', 'Allow installs from this source, then tap Install update'),
        );
      } else if (result == 'installer_opened') {
        setUpdateStatus(tr('تم فتح مثبت أندرويد', 'Android installer opened'));
      } else {
        setUpdateStatus(tr('تعذر فتح مثبت التحديث', 'Could not open the update installer'));
      }
    } on PlatformException catch (e) {
      setUpdateStatus(tr('خطأ التثبيت: ${e.message}', 'Installation error: ${e.message}'));
    } catch (e) {
      setUpdateStatus(tr('خطأ: ${shortError(e)}', 'Error: ${shortError(e)}'));
    }
  }

  String _formatCellSummary(Map<String, dynamic> data, {LatLng? location}) {
    final radio = data['radioTech']?.toString() ?? data['network']?.toString() ?? data['networkType']?.toString() ?? '';
    final isNr = radio.contains('NR') || radio.contains('5G');
    final channel = data['channel'] ?? data['arfcn'] ?? data['earfcn'] ?? '—';
    final position = location ?? freshActualGpsPosition;
    final gps = position == null
        ? tr('GPS: غير متاح', 'GPS: unavailable')
        : 'GPS: ${position.latitude.toStringAsFixed(5)}, ${position.longitude.toStringAsFixed(5)}';
    return [
      "${tr('الشركة', 'Carrier')}: ${data['carrier'] ?? tr('غير معروفة', 'Unknown')}",
      "${tr('الشبكة', 'Network')}: ${data['network'] ?? data['networkType'] ?? tr('غير معروفة', 'Unknown')}",
      'Radio: ${radio.isEmpty ? '—' : radio}',
      if (data['dataSubscriptionVerified'] != true)
        tr('القياس غير منسوب لشريحة بيانات مؤكدة', 'Measurement is not attributed to a verified data SIM'),
      if (data['dataSubscriptionVerified'] != true && data['dataNetworkStatusVerified'] == true)
        tr('حالة شريحة البيانات (وليست قياس الخلية):', 'Data SIM status (not the cell measurement):') +
          " ${data['dataCarrier'] ?? '—'} · ${data['dataNetworkType'] ?? '—'}",
      if (data['sampleAgeMillis'] == null)
        tr('وقت قياس المودم غير مؤكد أو انتهت صلاحيته', 'Modem sample time is unknown or expired'),
      '${isNr ? 'NCI' : 'Cell ID'}: ${data['cellId'] ?? '—'}',
      'PCI: ${data['pci'] ?? '—'}',
      'TAC: ${data['tac'] ?? '—'}',
      '${isNr ? 'NR-ARFCN' : 'EARFCN'}: $channel',
      if (!isNr) 'eNB ID: ${data['enbId'] ?? '—'}',
      'Band: ${data['band'] ?? '—'}',
      'RSSI: ${data['rssi'] ?? '—'} dBm',
      '${isNr ? 'SS-RSRP' : 'RSRP'}: ${data['rsrp'] ?? '—'} dBm',
      '${isNr ? 'SS-RSRQ' : 'RSRQ'}: ${data['rsrq'] ?? '—'} dB',
      '${isNr ? 'SS-SINR' : 'SINR'}: ${data['sinr'] ?? '—'} dB',
      gps,
    ].join('\n');
  }
  Future<void> _evaluateNetworkAlerts(
    Map<String, dynamic> data,
    int? currentRsrp,
  ) async {
    final sub = data['subscriptionId'];
    final sample = data['sampleTimestampNanos'];
    if (data['dataSubscriptionVerified'] != true || sub is! int || sub < 0 ||
        sample is! int || sample <= 0) {
      rsrpAlertTracker.reset();
      lastObservedCellId = null;
      lastObservedNetworkType = null;
      _lastAlertSubscription = null;
      _lastAlertSampleNanos = null;
      return;
    }
    if (_lastAlertSubscription != sub) {
      rsrpAlertTracker.reset();
      lastObservedCellId = null;
      lastObservedNetworkType = null;
      _lastAlertSubscription = sub;
      _lastAlertSampleNanos = null;
    }
    if (_lastAlertSampleNanos != null && sample <= _lastAlertSampleNanos!) return;
    _lastAlertSampleNanos = sample;
    final currentCellId = data['cellId']?.toString();
    final networkType = data['networkType']?.toString() ??
        data['radioTech']?.toString() ?? '';
    final messages = <String>[];

    if (lastObservedCellId != null &&
        currentCellId != null &&
        currentCellId.isNotEmpty &&
        currentCellId != lastObservedCellId) {
      messages.add(tr(
        'انتقل الهاتف إلى خلية جديدة: $lastObservedCellId ← $currentCellId',
        'Cell changed: $lastObservedCellId → $currentCellId',
      ));
    }

    final weakSignalAlert = rsrpAlertTracker.observe(
      scope: RsrpAlertTracker.scopeForCell(data),
      currentRsrp: currentRsrp,
      thresholdDbm: AppPreferences.networkAlertRsrpThreshold.value,
      enabled: AppPreferences.networkAlertsEnabled.value &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
    );
    if (weakSignalAlert) {
      messages.add(tr(
        'تدهورت قوة الإشارة إلى $currentRsrp dBm.',
        'Signal dropped to $currentRsrp dBm.',
      ));
    }

    final previously5G = lastObservedNetworkType?.toUpperCase().contains('5G') ?? false;
    final currently5G = networkType.toUpperCase().contains('5G');
    if (!previously5G && currently5G) {
      messages.add(tr(
        'تم اكتشاف اتصال 5G: $networkType',
        '5G connection detected: $networkType',
      ));
    }

    if (currentCellId != null && currentCellId.isNotEmpty) {
      lastObservedCellId = currentCellId;
    }
    if (networkType.isNotEmpty) lastObservedNetworkType = networkType;

    if (messages.isEmpty || !AppPreferences.networkAlertsEnabled.value) return;

    final now = DateTime.now();
    if (lastNetworkAlertAt != null &&
        now.difference(lastNetworkAlertAt!) < const Duration(seconds: 20)) {
      return;
    }
    lastNetworkAlertAt = now;
    if (weakSignalAlert) rsrpAlertTracker.markNotificationAttempted();

    try {
      final result = await platform.invokeMethod<String>(
        'showNetworkNotification',
        {
          'title': tr('تنبيه مراقبة الشبكة', 'Network monitor alert'),
          'body': messages.join('\n'),
          'id': 7301,
        },
      );
      if (result == 'permission_required' && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(
            'إذن الإشعارات غير مفعّل. افتح إعدادات التطبيق واسمح بالإشعارات.',
            'Notification permission is disabled. Allow it in Android app settings.',
          ))),
        );
      }
    } on PlatformException {
      // Measurement should continue even if the notification service is unavailable.
    }
  }

  Future<void> getSignal() =>
      _servingCellReadGate.runSignal(_readSignal);

  Future<void> _readSignal() async {
    if (!mounted) return;
    isReadingSignal = true;
    try {
      // Android requires runtime location permission to expose nearby cell data.
      var locationStatus = await Permission.locationWhenInUse.status;
      if (!locationStatus.isGranted) {
        locationStatus = await Permission.locationWhenInUse.request();
      }

      if (!locationStatus.isGranted) {
        throw Exception(tr('اسمح للتطبيق بالوصول إلى الموقع حتى يقرأ بيانات الأبراج', 'Allow location access so the app can read cell tower data'));
      }

      var phoneStatus = await Permission.phone.status;
      if (!phoneStatus.isGranted) {
        phoneStatus = await Permission.phone.request();
      }

      if (!phoneStatus.isGranted) {
        throw Exception(tr('اسمح بإذن الهاتف لقراءة معلومات الشبكة', 'Allow phone permission to read network information'));
      }

      final raw = await platform.invokeMethod('getCellData');
      if (raw is! Map) {
        throw Exception(tr('استجابة بيانات الشبكة غير صالحة', 'Invalid network data response'));
      }

      final data = Map<String, dynamic>.from(raw);
      final sampleReceivedAt = DateTime.now();
      if (!mounted) return;
      setState(() {
        _latestVerifiedRadioReadings = const [];
        _observeOrdinaryTowerCell(data);
      });

      List<Map<String, dynamic>> parsedNeighborCells = <Map<String, dynamic>>[];
      try {
        final neighborsRaw = await platform.invokeMethod('getNeighborCells');
        if (neighborsRaw is List) {
          parsedNeighborCells = neighborsRaw.whereType<Map>()
              .map((cell) => Map<String, dynamic>.from(cell)).toList();
        }
      } on PlatformException {
        // The serving-cell reading can still be displayed without neighbors.
      }
      List<Map<String, dynamic>> parsedSimCards = <Map<String, dynamic>>[];
      try {
        final rawSims = await platform.invokeMethod('getSimCards');
        if (rawSims is List) {
          parsedSimCards = rawSims.whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item)).toList();
        }
      } on PlatformException {
        // Main cell data remains available if subscription details are restricted.
      }

      final observedRsrp = (data['rsrp'] as num?)?.toInt();
      await _evaluateNetworkAlerts(data, observedRsrp);

      // Android may report an active 3G/5G/2G connection without exposing
      // a registered LTE cell. Show the real network state instead of
      // treating this expected condition as a platform failure.
      if (data['cellAvailable'] == false || (data['cellAvailable'] == null && data['lteAvailable'] == false)) {
        final hasScopedStatus = data['dataNetworkStatusVerified'] == true;
        final carrier = (hasScopedStatus ? data['dataCarrier'] : data['carrier'])?.toString().trim();
        final network = (hasScopedStatus ? data['dataNetworkType'] : data['networkType'])?.toString().trim();
        final carrierLabel =
            carrier == null || carrier.isEmpty ? tr('غير معروفة', 'Unknown') : carrier;
        final networkLabel =
            network == null || network.isEmpty ? tr('غير معروف', 'Unknown') : network;
        if (!mounted) return;
        setState(() {
          _latestVerifiedRadioReadings = const [];
          latestRsrp = null;
          latestSinr = null;
          latestRsrq = null;
          latestRssi = null;
          latestEnbId = null;
          latestBand = null;
          neighborCells = parsedNeighborCells;
          simCards = parsedSimCards;
          signalErrorMessage = tr('الشبكة الحالية: $networkLabel. الهاتف لم يزوّد التطبيق بخلية مسجّلة حالياً؛ لذلك لا يمكن عرض قياسات الخلية.', 'Current network: $networkLabel. The phone has not provided a registered cell, so cell measurements cannot be shown.');
          signalUpdatedAt = tr('تم تحديث حالة الشبكة', 'Network status updated');
          cellData =
              tr('الشركة: $carrierLabel\nالشبكة: $networkLabel\nحالة القياس: لا توجد خلية مسجّلة حالياً', 'Carrier: $carrierLabel\nNetwork: $networkLabel\nMeasurement status: No registered cell is currently available');
        });
        return;
      }

      final rsrp = (data['rsrp'] as num?)?.toInt();
      final sinr = (data['sinr'] as num?)?.toDouble();
      final rsrq = (data['rsrq'] as num?)?.toInt();
      await _saveSignalReading(data, rsrp, rsrq, sinr, parsedNeighborCells, parsedSimCards, sampleReceivedAt);

      if (!mounted) return;
      setState(() {
        _latestVerifiedRadioReadings = parseVerifiedDataSimRadioReadings(data);
        latestRsrp = rsrp;
        latestSinr = sinr;
        latestRsrq = rsrq;
        latestRssi = (data['rssi'] as num?)?.toInt();
        latestEnbId = (data['enbId'] as num?)?.toInt();
        latestBand = data['dataSubscriptionVerified'] == true ? data['band']?.toString() : null;
        neighborCells = parsedNeighborCells;
        simCards = parsedSimCards;

        if (rsrp != null) {
          signalHistory.add(rsrp);
          if (signalHistory.length > 30) signalHistory.removeAt(0);
        }
        if (sinr != null) {
          sinrHistory.add(sinr);
          if (sinrHistory.length > 30) sinrHistory.removeAt(0);
        }

        signalUpdatedAt = TimeOfDay.now().format(context);
        signalErrorMessage = null;
        cellData = _formatCellSummary({
          ...data,
          'rsrp': rsrp,
          'rsrq': rsrq,
          'sinr': sinr,
        }, location: freshActualGpsPosition);
      });
    } on PlatformException catch (e) {
      rsrpAlertTracker.reset();
      if (!mounted) return;
      final message = switch (e.code) {
        'UNAVAILABLE' =>
          tr('لا تتوفر بيانات LTE من الهاتف حالياً. قد تكون الشبكة على 3G أو أن بيانات البرج لم تصل بعد.', 'LTE data is not currently available. The phone may be on 3G, or cell information may not have arrived yet.'),
        'PERMISSION_DENIED' =>
          tr('يلزم السماح بصلاحية الموقع والهاتف حتى نتمكن من قراءة معلومات الشبكة.', 'Location and phone permissions are required to read network information.'),
        _ => tr('حدثت مشكلة أثناء جلب معلومات الشبكة. حاول مرة أخرى.', 'There was a problem reading network information. Please try again.'),
      };
      setState(() {
        _observeTowerCell(null);
        _latestVerifiedRadioReadings = const [];
        latestBand = null;
        signalErrorMessage = message;
        signalUpdatedAt = tr('لم تكتمل القراءة', 'Reading incomplete');
      });
    } catch (_) {
      rsrpAlertTracker.reset();
      if (mounted) {
        setState(() {
          _observeTowerCell(null);
          _latestVerifiedRadioReadings = const [];
          latestBand = null;
          signalErrorMessage = tr('تعذّر جلب معلومات الإشارة حالياً. حاول إعادة القراءة.', 'Signal information is unavailable. Please try again.');
          signalUpdatedAt = tr('لم تكتمل القراءة', 'Reading incomplete');
        });
      }
    } finally {
      isReadingSignal = false;
    }
  }


  Future<String?> _ensureCellDatabaseApiKey({bool replaceExisting = false}) async {
    try {
      final existing = await platform.invokeMethod<String>('getCellDatabaseApiKey');
      if (!replaceExisting && existing != null && existing.trim().isNotEmpty) return existing.trim();
    } on PlatformException {
      // Continue to the setup dialog and explain the storage limitation if saving fails.
    }
    if (!mounted) return null;

    final controller = TextEditingController();
    try {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(tr('مفتاح قاعدة بيانات الأبراج', 'Cell database API key')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr(
                  'لإظهار موقع البرج والمسافة، نحتاج مفتاح OpenCelliD. أنشئ حساباً في موقع OpenCelliD وانسخ مفتاح API من لوحة حسابك.',
                  'To show the cell position and distance, an OpenCelliD API key is required. Create an account and copy the API key from its dashboard.',
                )),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: tr('مفتاح API', 'API key'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  tr(
                    'يُحفظ المفتاح مشفراً داخل Android Keystore على جهازك، ويُرسل فقط إلى opencellid.org عند طلب تحديد البرج.',
                    'The key is encrypted with Android Keystore on this device and sent only to opencellid.org when you request a cell lookup.',
                  ),
                  style: TextStyle(color: mutedTextColor, fontSize: 11),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(tr('إلغاء', 'Cancel')),
            ),
            TextButton(
              onPressed: () async {
                try {
                  await platform.invokeMethod<bool>(
                    'setCellDatabaseApiKey',
                    {'apiKey': controller.text.trim()},
                  );
                  if (dialogContext.mounted) Navigator.of(dialogContext).pop(true);
                } catch (_) {
                  if (dialogContext.mounted) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      SnackBar(content: Text(tr(
                        'تعذر حفظ المفتاح المشفر على هذا الجهاز.',
                        'Could not securely save the API key on this device.',
                      ))),
                    );
                  }
                }
              },
              child: Text(tr('حفظ المفتاح', 'Save key')),
            ),
            TextButton(
              onPressed: () async {
                try {
                  await platform.invokeMethod<bool>('openCellDatabaseRegistration');
                } on PlatformException {
                  // The registration URL is also shown in the setup instructions.
                }
              },
              child: Text('OpenCelliD'),
            ),
          ],
        ),
      );
      if (accepted != true) return null;
      return await platform.invokeMethod<String>('getCellDatabaseApiKey');
    } finally {
      controller.dispose();
    }
  }


  Future<void> _changeCellDatabaseApiKey() async {
    try {
      final replacement = await _ensureCellDatabaseApiKey(replaceExisting: true);
      if (mounted && replacement != null && replacement.isNotEmpty) {
        setState(() {
          towerLookupStatus = tr('تم حفظ مفتاح OpenCelliD الجديد بشكل مشفر.', 'The new OpenCelliD key was saved securely.');
        });
      }
    } on PlatformException {
      if (mounted) {
        setState(() {
          towerLookupStatus = tr('تعذر تغيير مفتاح قاعدة الأبراج.', 'Could not change the cell database key.');
        });
      }
    }
  }

  // A global cached list can show other SIMs or a sample older than the last
  // scoped callback. It cannot establish a handover or cancel an in-flight query.
  void _observeOrdinaryTowerCell(Map<String, dynamic> data) {
    final active = data['activeDataSubscriptionId'];
    if (active is int && active >= 0 && _lastTowerObservationSubscription != null &&
        active != _lastTowerObservationSubscription) {
      _observeTowerCell(null);
      _lastTowerObservationSubscription = active;
      _lastTowerObservationNanos = null;
    }
    final timestamp = data['sampleTimestampNanos'];
    final age = data['sampleAgeMillis'];
    final trusted = data['dataSubscriptionVerified'] == true &&
        data['cellAvailable'] == true && active is int && active >= 0 &&
        data['subscriptionId'] == active && timestamp is int && timestamp > 0 &&
        age is int && age >= 0 && age <= 30000 &&
        (_lastTowerObservationNanos == null || timestamp >= _lastTowerObservationNanos!);
    _ordinaryTowerScopeUnconfirmed = !trusted;
    if (!trusted) {
      if (!_towerCellGuard.hasIdentity) latestCellSnapshot = null;
      return;
    }
    _observeTowerCell(data);
  }

  // Called inside setState. Measurements for a different serving cell must
  // never be displayed using the current cell's identity.
  void _observeTowerCell(Map<String, dynamic>? cell) {
    latestCellSnapshot = cell;
    final sub = cell?['subscriptionId'];
    final sample = cell?['sampleTimestampNanos'];
    _lastTowerObservationSubscription = sub is int && sub >= 0 ? sub : null;
    _lastTowerObservationNanos = sample is int && sample > 0 ? sample : null;
    if (cell?['freshnessVerified'] == true) _ordinaryTowerScopeUnconfirmed = false;
    if (!_towerCellGuard.observe(cell)) return;
    _lastVerifiedLookupObservation = null;
    final hadTower = connectedTowerPosition != null || locatingConnectedTower;
    connectedTowerPosition = null;
    connectedTowerVerifiedSnapshot = null;
    connectedTowerRangeMeters = null;
    connectedTowerSamples = null;
    towerLookupStatus = !hadTower ? '' : tr(
      'تغيّرت الخلية. أعد تحديد موقع البرج.',
      'The serving cell changed. Locate the tower again.',
    );
  }

  Future<void> _readLookupIdentity() async {
    if (!mounted) return;
    _lastVerifiedLookupObservation = null;
    try {
      final raw = await platform.invokeMethod('getFreshLookupCellData');
      if (!mounted) return;
      final data = verifiedLookupCell(raw);
      setState(() => _observeTowerCell(data));
      if (!_towerCellGuard.hasIdentity) {
        throw StateError('Incomplete current cell identity');
      }
      _lastVerifiedLookupObservation = VerifiedLookupObservation(
        data, _towerCellGuard.generation);
    } catch (_) {
      final message = tr(
        'لم يؤكد المودم قراءة حديثة للخلية. قد يقيّد أندرويد التحديثات؛ أعد المحاولة بعد قليل.',
        'The modem did not confirm a fresh serving-cell reading. Android may limit refreshes; try again shortly.',
      );
      if (mounted) {
        setState(() {
          _observeTowerCell(null);
          towerLookupStatus = message;
        });
      }
      throw CellTowerLookupException(message);
    }
  }

  Future<bool> _performGpsRead({
    required LocationAccuracy accuracy,
    required Duration timeout,
  }) async {
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(accuracy: accuracy, timeLimit: timeout),
      );
      if (!mounted) return false;
      if (!isTowerGpsFresh(position.timestamp, DateTime.now())) {
        throw StateError('GPS fix is not current');
      }
      setState(() => _recordActualGps(position));
      _gpsAcquisitionPolicy.recordSuccess();
      return freshActualGpsPosition != null;
    } catch (_) {
      _gpsAcquisitionPolicy.recordFailure(DateTime.now());
      return false;
    }
  }

  Future<bool> _acquireActualGps({
    bool explicit = false,
    bool requireNew = false,
    LocationAccuracy accuracy = LocationAccuracy.low,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    if (!mounted) return false;
    if (!requireNew && freshActualGpsPosition != null) return true;
    final active = _gpsReadInFlight;
    if (active != null) {
      final okay = await active;
      if (identical(_gpsReadInFlight, active)) _gpsReadInFlight = null;
      if (!mounted) return false;
      if (!requireNew && okay && freshActualGpsPosition != null) return true;
      if (!requireNew && !explicit) return false;
      // Tower lookup requires a fix acquired after key setup, not an older
      // in-flight signal sample. The existing flight is never duplicated.
      return _acquireActualGps(explicit: explicit, requireNew: requireNew,
          accuracy: accuracy, timeout: timeout);
    }
    if (!_gpsAcquisitionPolicy.shouldRead(latestActualGpsAt, DateTime.now(),
          explicit: explicit)) return false;
    lastGpsSampleAt = DateTime.now();
    final future = _performGpsRead(accuracy: accuracy, timeout: timeout);
    _gpsReadInFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_gpsReadInFlight, future)) _gpsReadInFlight = null;
    }
  }

  Future<void> _captureLookupGps() async {
    final okay = await _acquireActualGps(
      explicit: true, requireNew: true,
      accuracy: LocationAccuracy.high,
      timeout: const Duration(seconds: 15),
    );
    if (!mounted) return;
    if (!okay || freshActualGpsPosition == null) {
      throw CellTowerLookupException(tr(
        'لم يتوفر موقع GPS حديث. أعد المحاولة.',
        'A current GPS fix was not available. Try again.',
      ));
    }
  }

  Future<void> _locateCurrentMapPosition() async {
    if (_locatingMapGps || !mounted) return;
    setState(() => _locatingMapGps = true);
    try {
      if (freshActualGpsPosition == null) {
        var permission = await Permission.locationWhenInUse.status;
        if (!permission.isGranted) permission = await Permission.locationWhenInUse.request();
        if (!mounted) return;
        if (permission.isGranted) {
          // User explicitly requested location: bypass only the automatic retry
          // backoff and do not depend on a separate cellular signal read.
          await _acquireActualGps(explicit: true, accuracy: LocationAccuracy.high,
              timeout: const Duration(seconds: 15));
        }
      }
      if (!mounted) return;
      final fix = freshActualGpsPosition;
      if (fix != null) {
        mapController.move(fix, 15);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
          tr('لم يتوفر موقع GPS حديث.', 'A current GPS fix is unavailable.'),
        )));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
          tr('لم يتوفر موقع GPS حديث.', 'A current GPS fix is unavailable.'),
        )));
      }
    } finally {
      if (mounted) setState(() => _locatingMapGps = false);
    }
  }

  Future<void> _lookupConnectedTower() async {
    if (locatingConnectedTower || !mounted) return;
    setState(() {
      locatingConnectedTower = true;
      towerLookupStatus = tr(
        'أقرأ الخلية المتصل بها وأحدد موقعك...',
        'Reading the serving cell and your location...',
      );
    });
    int? lookupGeneration;
    try {
      // Ordinary signal reads may be cached. Use them only for the existing
      // explicit permission/status flow; never authorize a tower query with them.
      await _servingCellReadGate.refreshSignal(_readSignal);
      if (!mounted) return;
      final locationPermission = await Permission.locationWhenInUse.status;
      final phonePermission = await Permission.phone.status;
      if (!mounted) return;
      if (!locationPermission.isGranted || !phonePermission.isGranted) {
        throw CellTowerLookupException(tr(
          'يلزم السماح بصلاحيتي الموقع والهاتف لتأكيد الخلية.',
          'Location and phone permission are required to confirm the serving cell.',
        ));
      }

      final apiKey = await _ensureCellDatabaseApiKey();
      if (!mounted) return;
      if (apiKey == null || apiKey.isEmpty) {
        if (mounted) {
          setState(() => towerLookupStatus = tr(
            'تم إلغاء إعداد مفتاح قاعدة الأبراج.',
            'Cell database setup was cancelled.',
          ));
        }
        return;
      }

      // Key setup can take arbitrarily long. Acquire an actual GPS fix only
      // after the key flow, then verify the current serving cell.
      await _captureLookupGps();
      if (!mounted) return;
      // GPS/key setup can outlast a handover. Only a native timestamp-verified
      // modem callback after setup can authorize the single external query.
      await _servingCellReadGate.refreshIdentity(_readLookupIdentity);
      if (!mounted) return;
      final observed = _lastVerifiedLookupObservation;
      if (observed == null || !_towerCellGuard.hasIdentity ||
          !observed.matches(_towerCellGuard.generation)) {
        throw CellTowerLookupException(tr(
          'لم تتأكد هوية الخلية الحالية.', 'Current serving cell is not confirmed.'));
      }
      final cell = observed.cell;
      final generation = observed.generation;
      lookupGeneration = generation;
      bool isCurrent() => mounted && _towerCellGuard.isCurrent(generation);
      final confirmationInterval = Stopwatch()..start();
      final tower = await CellTowerLocator().lookup(apiKey: apiKey, cell: cell);
      if (!isCurrent()) return;
      // At most two modem refresh requests per explicit lookup. A small minimum
      // spacing avoids a back-to-back burst; Android may still decline freshness.
      final remaining = const Duration(seconds: 3) - confirmationInterval.elapsed;
      if (remaining > Duration.zero) await Future<void>.delayed(remaining);
      if (!isCurrent()) return;
      // A slow request can expire the initial GPS fix. Reacquire at most once
      // before the final radio confirmation, not afterward.
      if (freshActualGpsPosition == null) {
        await _captureLookupGps();
        if (!isCurrent()) return;
      }
      await _servingCellReadGate.refreshIdentity(_readLookupIdentity);
      if (!isCurrent()) return;
      final confirmed = _lastVerifiedLookupObservation;
      if (confirmed == null || !confirmed.matches(generation)) return;
      final verifiedSnapshot = confirmed.cell;
      if (tower == null) {
        throw CellTowerLookupException(
          tr(
            'لم نعثر على إحداثيات لهذه الخلية في قاعدة OpenCelliD. هذا لا يعني عدم وجود برج؛ قد تكون الخلية غير مسجلة في قاعدة البيانات.',
            'OpenCelliD has no coordinates for this cell. The tower may exist but not yet be present in the community database.',
          ),
        );
      }

      final towerPosition = LatLng(tower.latitude, tower.longitude);
      final displayPosition = freshActualGpsPosition;
      final distance = approximateTowerDistance(displayPosition, towerPosition);
      if (!mounted) return;
      setState(() {
        connectedTowerPosition = towerPosition;
        connectedTowerVerifiedSnapshot = verifiedSnapshot;
        connectedTowerRangeMeters = tower.rangeMeters;
        connectedTowerSamples = tower.samples;
        towerLookupStatus = tr(
          'تم تحديد موقع الخلية من قاعدة OpenCelliD. الإحداثيات تقديرية؛ والدائرة تمثل هامش تقدير الموقع وليست مدى تغطية الشبكة.',
          'Cell position found in OpenCelliD. Coordinates are estimates, and the circle shows location uncertainty, not radio coverage.',
        );
      });

      if (displayPosition == null || distance == null) {
        mapController.move(towerPosition, 14);
        return;
      }
      final midpoint = LatLng(
        (displayPosition.latitude + towerPosition.latitude) / 2,
        (displayPosition.longitude + towerPosition.longitude) / 2,
      );
      final double zoom = distance < 700
          ? 14.5
          : distance < 2500
              ? 13.0
              : distance < 8000
                  ? 11.0
                  : 9.0;
      mapController.move(midpoint, zoom);
    } catch (error) {
      final generation = lookupGeneration;
      if (mounted && (generation == null || _towerCellGuard.isCurrent(generation))) {
        setState(() {
          towerLookupStatus = error is CellTowerLookupException
              ? error.message
              : tr('تعذر تحديد البرج: ' + error.toString(), 'Could not locate the cell: ' + error.toString());
          connectedTowerPosition = null;
          connectedTowerVerifiedSnapshot = null;
          connectedTowerRangeMeters = null;
          connectedTowerSamples = null;
        });
      }
    } finally {
      if (mounted) setState(() => locatingConnectedTower = false);
    }
  }

  Future<void> _showBandLockInfo() async {
    final currentBand = latestBand?.trim().isNotEmpty == true
        ? latestBand!
        : tr('غير متاح حالياً', 'Not currently available');
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('قفل نطاقات LTE / 5G', 'LTE / 5G band lock')),
        content: Text(
          tr(
            'النطاق الحالي: ' + currentBand + '\n\nأندرويد لا يمنح التطبيقات العادية صلاحية إجبار المودم على B1 أو B3 أو B7 أو غيرها. القفل الحقيقي يحتاج صلاحية نظام MODIFY_PHONE_STATE أو امتيازات شركة الاتصالات، وقد يختلف حسب مودم الهاتف. لذلك لن أفعّل خياراً شكلياً قد يوهمك أن النطاق تثبّت.',
            'Current band: ' + currentBand + '\n\nAndroid does not let ordinary apps force the modem to B1, B3, B7 or other bands. Real band locking requires the privileged MODIFY_PHONE_STATE permission or carrier privileges and depends on the phone modem. This app will not show a fake lock control.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(tr('إغلاق', 'Close')),
          ),
        ],
      ),
    );
  }

  String _formatTowerDistance(double meters) {
    if (meters >= 1000) return (meters / 1000).toStringAsFixed(2) + ' كم';
    return meters.round().toString() + ' متر';
  }

  List<Marker> buildHistoryMarkers() {
    final markers = <Marker>[];
    final seen = <String>{};
    final currentFix = freshActualGpsPosition;
    final currentKey = currentFix == null
        ? null
        : '${currentFix.latitude.toStringAsFixed(4)},${currentFix.longitude.toStringAsFixed(4)}';
    for (final record in readingHistory) {
      final lat = record['latitude'];
      final lon = record['longitude'];
      if (lat is! num || lon is! num) continue;
      final latitude = lat.toDouble();
      final longitude = lon.toDouble();
      final key = '${latitude.toStringAsFixed(4)},${longitude.toStringAsFixed(4)}';
      if (key == currentKey || !seen.add(key)) continue;
      markers.add(Marker(
        point: LatLng(latitude, longitude),
        width: 34,
        height: 38,
        child: GestureDetector(
          onTap: () {
            final stamp = _formatReadingTime(record['time']);
            final radio = record['radioTech'] ?? record['network'] ?? '—';
            final value = record['rsrp'] ?? '—';
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('${tr('قراءة محفوظة', 'Saved reading')} · $stamp · $radio · RSRP $value dBm'),
            ));
          },
          child: const Icon(Icons.location_on, color: Color(0xFFFFB74D), size: 30),
        ),
      ));
      if (markers.length >= 100) break;
    }
    return markers;
  }
  Widget buildSignalErrorCard() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10, bottom: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF332719),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.orangeAccent.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.signal_cellular_connected_no_internet_4_bar,
              color: Colors.orangeAccent, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('بيانات الإشارة غير متاحة', 'Signal data unavailable'),
                    style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14)),
                const SizedBox(height: 5),
                Text(signalErrorMessage ?? tr('تعذّر جلب معلومات الشبكة.', 'Could not read network information.'),
                    style: const TextStyle(
                        color: Colors.white70, fontSize: 12, height: 1.5)),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    onPressed: getSignal,
                    icon: const Icon(Icons.refresh, size: 17),
                    label: Text(tr('إعادة المحاولة', 'Try again')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.orangeAccent,
                      side: const BorderSide(color: Colors.orangeAccent),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget buildSimCards() {
    if (simCards.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: panelColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.sim_card, color: accentColor, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('معلومات الشرائح', 'SIM card measurements'),
                style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w800))),
            Text('${simCards.length}', style: TextStyle(color: accentColor, fontWeight: FontWeight.bold)),
          ]),
          const SizedBox(height: 8),
          ...simCards.map((sim) {
            final slot = sim['slot']?.toString() ?? '?';
            final name = sim['displayName']?.toString().trim();
            final carrier = sim['carrier']?.toString().trim();
            final radio = sim['radioTech']?.toString() ?? sim['networkType']?.toString() ?? '—';
            final cellId = sim['cellId']?.toString() ?? '—';
            final band = sim['band']?.toString() ?? '—';
            final rsrp = sim['rsrp']?.toString() ?? '—';
            final rsrq = sim['rsrq']?.toString() ?? '—';
            final sinr = sim['sinr']?.toString() ?? '—';
            final rssi = sim['rssi']?.toString() ?? '—';
            final enb = sim['enbId']?.toString() ?? '—';
            return Container(
              margin: const EdgeInsets.only(top: 7),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: subPanelColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(Icons.sim_card, color: accentColor, size: 17),
                    const SizedBox(width: 7),
                    Expanded(child: Text(
                      '${tr('الشريحة', 'SIM')} $slot · ${(name?.isNotEmpty == true) ? name : ((carrier?.isNotEmpty == true) ? carrier : tr('غير معروفة', 'Unknown'))}',
                      style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w800),
                    )),
                    Text(radio, style: TextStyle(color: mutedTextColor, fontSize: 10)),
                  ]),
                  const SizedBox(height: 6),
                  Text(
                    sim['dataSubscriptionVerified'] == true ? 'Cell: $cellId  •  Band: $band' : tr('قياس الخلية غير مؤكد لهذه الشريحة', 'No verified cell measurement for this SIM'),
                    style: TextStyle(color: mutedTextColor, fontSize: 11),
                  ),
                  Text(
                    'RSRP: $rsrp dBm  •  RSRQ: $rsrq dB  •  SINR: $sinr dB',
                    style: TextStyle(color: mutedTextColor, fontSize: 11),
                  ),
                  Text(
                    'RSSI: $rssi dBm  •  eNB ID: $enb',
                    style: TextStyle(color: mutedTextColor, fontSize: 11),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget buildNeighborCells() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: panelColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withValues(alpha: 0.32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.cell_tower, color: accentColor, size: 20),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  tr('الخلايا القريبة (كل الشرائح)', 'Nearby cells (all SIMs)'),
                  style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w800),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${neighborCells.length}',
                  style: TextStyle(color: accentColor, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (neighborCells.isEmpty)
            Text(
              tr(
                'لا توجد بيانات خلايا مجاورة متاحة حالياً من الجهاز أو الشبكة',
                'No neighboring cell data is currently available',
              ),
              style: TextStyle(color: mutedTextColor, fontSize: 12, height: 1.45),
            )
          else
            ...neighborCells.asMap().entries.map((entry) {
              final index = entry.key;
              final cell = entry.value;
              final registered = cell['registered'] == true;
              final radio = cell['radioTech']?.toString() ?? '4G LTE';
              final isNr = radio.contains('NR') || cell['arfcn'] != null;
              final channelName = isNr ? 'NR-ARFCN' : 'EARFCN';
              final channel = isNr ? cell['arfcn'] : cell['earfcn'];
              final cellName = isNr ? 'NCI' : 'Cell ID';
              String value(String key) => cell[key]?.toString() ?? '—';

              return Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: subPanelColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: registered
                        ? const Color(0xFF237D74)
                        : Theme.of(context).dividerColor,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          registered ? Icons.check_circle : Icons.radio_button_unchecked,
                          color: registered ? const Color(0xFF16A36A) : mutedTextColor,
                          size: 15,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            registered
                                ? tr('الخلية المتصل بها', 'Serving cell')
                                : tr('خلية مجاورة ${index + 1}', 'Neighbor cell ${index + 1}'),
                            style: TextStyle(
                              color: registered ? const Color(0xFF16A36A) : accentColor,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          isNr ? '5G NR' : '4G LTE',
                          style: TextStyle(color: mutedTextColor, fontSize: 10),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Text(
                      '$cellName: ${value('cellId')}   |   PCI: ${value('pci')}   |   TAC: ${value('tac')}',
                      style: TextStyle(color: primaryTextColor, fontSize: 11),
                    ),
                    Text(
                      '$channelName: ${channel?.toString() ?? '—'}',
                      style: TextStyle(color: mutedTextColor, fontSize: 11),
                    ),
                    Text(
                      'Band: ${value('band')}  •  RSSI: ${value('rssi')} dBm',
                      style: TextStyle(color: mutedTextColor, fontSize: 11),
                    ),
                    if (!isNr)
                      Text('eNB ID: ${value('enbId')}', style: TextStyle(color: mutedTextColor, fontSize: 11)),
                    Text(
                      '${isNr ? 'SS-RSRP' : 'RSRP'}: ${value('rsrp')} dBm   |   ${isNr ? 'SS-RSRQ' : 'RSRQ'}: ${value('rsrq')} dB',
                      style: TextStyle(color: mutedTextColor, fontSize: 11),
                    ),
                    Text(
                      '${isNr ? 'SS-SINR' : 'SINR'}: ${value('sinr')} dB',
                      style: TextStyle(color: mutedTextColor, fontSize: 11),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  void setAutoRefresh(bool enabled) {
    signalTimer?.cancel();
    setState(() => autoRefresh = enabled);
    if (enabled) {
      getSignal();
      signalTimer = Timer.periodic(const Duration(seconds: 10), (_) => getSignal());
    }
  }

  Future<void> copyReport() async {
    await Clipboard.setData(ClipboardData(text: 'IRAQ NETWORK MONITOR\n$signalUpdatedAt\n$cellData'));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('تم نسخ تقرير الشبكة', 'Network report copied'))));
  }

  @override
  void dispose() {
    _towerGpsExpiryTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    AppPreferences.networkAlertsEnabled.removeListener(rsrpAlertTracker.reset);
    AppPreferences.networkAlertRsrpThreshold.removeListener(rsrpAlertTracker.reset);
    signalTimer?.cancel();
    updateCheckTimer?.cancel();
    internetSpeedTestService?.cancel();
    udpDnsDiagnosticsService?.cancel();
    channelInput.dispose();
    distanceInput.dispose();
    frequencyInput.dispose();
    updateProgressMessage.dispose();
    super.dispose();
  }

  String quality(num? v, {bool rsrp = false}) {
    if (v == null) return tr('غير متاح', 'Unavailable');
    if (rsrp) return v >= -85 ? tr('ممتاز', 'Excellent') : v >= -100 ? tr('جيد', 'Good') : v >= -110 ? tr('متوسط', 'Fair') : tr('ضعيف', 'Weak');
    return v >= 20 ? tr('ممتاز', 'Excellent') : v >= 10 ? tr('جيد', 'Good') : v >= 0 ? tr('متوسط', 'Fair') : tr('ضعيف', 'Weak');
  }

  Widget metric(String name, num? value, String unit, String status) => Container(
    width: 98,
    padding: const EdgeInsets.all(11),
    decoration: BoxDecoration(
      color: panelColor,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: accentColor.withValues(alpha: 0.28)),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(name, style: TextStyle(color: mutedTextColor, fontSize: 11, fontWeight: FontWeight.w600)),
      Text(
        value == null ? '—' : '${value is double ? value.toStringAsFixed(1) : value} $unit',
        style: TextStyle(color: accentColor, fontSize: 18, fontWeight: FontWeight.bold),
      ),
      Text(status, style: TextStyle(color: mutedTextColor, fontSize: 10)),
    ]),
  );

  double _log10(double value) => math.log(value) / math.ln10;

  void calculateChannelFrequency() {
    final channel = int.tryParse(channelInput.text.trim());
    if (channel == null || channel < 0) {
      setState(() => channelResult = tr('أدخل رقم قناة صحيحاً.', 'Enter a valid channel number.'));
      return;
    }

    if (channelCalculatorMode == 0) {
      final bands = lteChannelDirection == 0
          ? const <Map<String, num>>[
              {'band': 1, 'first': 0, 'last': 599, 'base': 2110, 'offset': 0, 'tdd': 0},
              {'band': 3, 'first': 1200, 'last': 1949, 'base': 1805, 'offset': 1200, 'tdd': 0},
              {'band': 7, 'first': 2750, 'last': 3449, 'base': 2620, 'offset': 2750, 'tdd': 0},
              {'band': 8, 'first': 3450, 'last': 3799, 'base': 925, 'offset': 3450, 'tdd': 0},
              {'band': 20, 'first': 6150, 'last': 6449, 'base': 791, 'offset': 6150, 'tdd': 0},
              {'band': 28, 'first': 9210, 'last': 9659, 'base': 758, 'offset': 9210, 'tdd': 0},
              {'band': 38, 'first': 37750, 'last': 38249, 'base': 2570, 'offset': 37750, 'tdd': 1},
              {'band': 40, 'first': 38650, 'last': 39649, 'base': 2300, 'offset': 38650, 'tdd': 1},
              {'band': 41, 'first': 39650, 'last': 41589, 'base': 2496, 'offset': 39650, 'tdd': 1},
              {'band': 42, 'first': 41590, 'last': 43589, 'base': 3400, 'offset': 41590, 'tdd': 1},
              {'band': 43, 'first': 43590, 'last': 45589, 'base': 3600, 'offset': 43590, 'tdd': 1},
            ]
          : const <Map<String, num>>[
              {'band': 1, 'first': 18000, 'last': 18599, 'base': 1920, 'offset': 18000, 'tdd': 0},
              {'band': 3, 'first': 19200, 'last': 19949, 'base': 1710, 'offset': 19200, 'tdd': 0},
              {'band': 7, 'first': 20750, 'last': 21449, 'base': 2500, 'offset': 20750, 'tdd': 0},
              {'band': 8, 'first': 21450, 'last': 21799, 'base': 880, 'offset': 21450, 'tdd': 0},
              {'band': 20, 'first': 24150, 'last': 24449, 'base': 832, 'offset': 24150, 'tdd': 0},
              {'band': 28, 'first': 27210, 'last': 27659, 'base': 703, 'offset': 27210, 'tdd': 0},
              {'band': 38, 'first': 37750, 'last': 38249, 'base': 2570, 'offset': 37750, 'tdd': 1},
              {'band': 40, 'first': 38650, 'last': 39649, 'base': 2300, 'offset': 38650, 'tdd': 1},
              {'band': 41, 'first': 39650, 'last': 41589, 'base': 2496, 'offset': 39650, 'tdd': 1},
              {'band': 42, 'first': 41590, 'last': 43589, 'base': 3400, 'offset': 41590, 'tdd': 1},
              {'band': 43, 'first': 43590, 'last': 45589, 'base': 3600, 'offset': 43590, 'tdd': 1},
            ];
      Map<String, num>? selected;
      for (final band in bands) {
        if (channel >= band['first']! && channel <= band['last']!) {
          selected = band;
          break;
        }
      }
      if (selected == null) {
        setState(() => channelResult = tr(
          lteChannelDirection == 0
              ? 'قناة DL هذه ليست ضمن نطاقات LTE المضافة حالياً.'
              : 'قناة UL هذه ليست ضمن نطاقات LTE المضافة حالياً.',
          lteChannelDirection == 0
              ? 'This downlink EARFCN is outside the LTE bands currently included.'
              : 'This uplink EARFCN is outside the LTE bands currently included.',
        ));
        return;
      }
      final frequency = selected['base']! +
          0.1 * (channel - selected['offset']!);
      final isTdd = selected['tdd'] == 1;
      final linkLabel = lteChannelDirection == 0
          ? tr('التنزيل DL', 'Downlink (DL)')
          : tr('الرفع UL', 'Uplink (UL)');
      final duplexLabel = isTdd ? 'TDD' : 'FDD';
      setState(() {
        channelResult = 'LTE Band ${selected!['band']} · $duplexLabel\n'
            'EARFCN: $channel\n'
            '$linkLabel: ${frequency.toStringAsFixed(2)} MHz'
            '${isTdd ? '\n' + tr('قناة TDD نفسها للرفع والتنزيل', 'TDD uses the same channel number and frequency for UL and DL') : ''}';
      });
      return;
    }

    if (channel > 3279165) {
      setState(() => channelResult = tr('NR-ARFCN يجب أن يكون بين 0 و3,279,165.', 'NR-ARFCN must be between 0 and 3,279,165.'));
      return;
    }

    final double frequencyMHz;
    if (channel <= 599999) {
      frequencyMHz = channel * 0.005;
    } else if (channel <= 2016666) {
      frequencyMHz = 3000 + (channel - 600000) * 0.015;
    } else {
      frequencyMHz = 24250.08 + (channel - 2016667) * 0.06;
    }
    setState(() {
      channelResult = '5G NR\nNR-ARFCN: $channel\n'
          'Frequency: ${frequencyMHz.toStringAsFixed(3)} MHz';
    });
  }

  void calculatePathLoss() {
    final distanceKm = double.tryParse(distanceInput.text.trim());
    final frequencyMHz = double.tryParse(frequencyInput.text.trim());
    if (distanceKm == null || frequencyMHz == null ||
        distanceKm <= 0 || frequencyMHz <= 0) {
      setState(() => pathLossResult = tr(
        'أدخل مسافة بالكيلومتر وتردداً بالميغاهرتز أكبر من صفر.',
        'Enter a distance in km and frequency in MHz, both greater than zero.',
      ));
      return;
    }
    final loss = 32.44 + 20 * _log10(distanceKm) + 20 * _log10(frequencyMHz);
    setState(() {
      pathLossResult = '${loss.toStringAsFixed(2)} dB  •  FSPL';
    });
  }

  String get signalDiagnosis {
    if (latestRsrp == null) {
      return tr(
        'اقرأ الإشارة أولاً حتى نحلّل قوة التغطية.',
        'Read the signal first to analyze coverage quality.',
      );
    }
    final parts = <String>[];
    if (latestRsrp! <= -115) {
      parts.add(tr(
        'قوة RSRP ضعيفة جداً؛ الاحتمال الأكبر ضعف التغطية أو البعد عن موقع الخلية أو وجود عوائق.',
        'RSRP is very weak; poor coverage, distance from the cell, or physical obstructions are likely.',
      ));
    } else if (latestRsrp! <= -105) {
      parts.add(tr(
        'قوة RSRP ضعيفة؛ جرّب مكاناً مفتوحاً أو أقرب إلى جهة البرج.',
        'RSRP is weak; try an open location or move toward the cell site.',
      ));
    } else if (latestRsrp! <= -95) {
      parts.add(tr(
        'قوة RSRP متوسطة؛ التغطية موجودة لكنها ليست قوية.',
        'RSRP is fair; coverage is present but not strong.',
      ));
    } else {
      parts.add(tr(
        'قوة RSRP جيدة؛ ضعف السرعة لا يبدو ناتجاً عن ضعف مستوى الإشارة وحده.',
        'RSRP is good; slow data is unlikely to be caused by signal level alone.',
      ));
    }

    if (latestSinr == null) {
      parts.add(tr(
        'لا توجد قراءة SINR/RSSNR من المودم حالياً؛ لا يمكن الجزم بمستوى التداخل.',
        'The modem did not expose SINR/RSSNR; interference quality cannot be assessed yet.',
      ));
    } else if (latestSinr! < 0) {
      parts.add(tr(
        'SINR منخفض وسالب؛ توجد جودة راديوية سيئة قد ترتبط بالتداخل أو ازدحام الخلية. لا يمكن إثبات الازدحام من هذه القراءة وحدها.',
        'SINR is negative; radio quality is poor and may reflect interference or cell load. This reading alone cannot prove congestion.',
      ));
    } else if (latestSinr! < 10) {
      parts.add(tr(
        'SINR متوسط؛ يوجد مجال لتحسين جودة الإشارة.',
        'SINR is fair; radio quality could be improved.',
      ));
    } else {
      parts.add(tr(
        'SINR جيد؛ جودة الإشارة الراديوية تبدو مقبولة.',
        'SINR is good; radio quality appears healthy.',
      ));
    }
    return parts.join('\n\n');
  }

  Future<void> runTcpLatencyTest() async {
    if (testingTcpLatency) return;
    setState(() {
      testingTcpLatency = true;
      tcpLatencyResult = tr(
        'يتم فحص 3 وجهات، بثلاث محاولات لكل وجهة...',
        'Testing 3 endpoints with 3 attempts per endpoint...',
      );
      tcpEndpointResults = <TcpEndpointResult>[];
    });

    try {
      final results = await Future.wait(
        NetworkDiagnostics.endpoints.map((endpoint) async {
          final samples = <int?>[];
          for (var attempt = 0; attempt < 3; attempt++) {
            Socket? socket;
            final stopwatch = Stopwatch()..start();
            try {
              socket = await Socket.connect(
                endpoint.host,
                endpoint.port,
                timeout: const Duration(seconds: 4),
              );
              stopwatch.stop();
              samples.add(stopwatch.elapsedMilliseconds);
            } catch (_) {
              stopwatch.stop();
              samples.add(null);
            } finally {
              socket?.destroy();
            }
            if (attempt < 2) {
              await Future.delayed(const Duration(milliseconds: 150));
            }
          }
          return TcpEndpointResult(
            endpoint: endpoint,
            stats: NetworkDiagnostics.summarize(samples),
          );
        }),
      );

      if (mounted) {
        final successful = results.fold<int>(
          0,
          (total, result) => total + result.stats.successes,
        );
        final attempts = results.fold<int>(
          0,
          (total, result) => total + result.stats.attempts,
        );
        setState(() {
          tcpEndpointResults = results;
          tcpLatencyResult = tr(
            'اكتمل الفحص: نجح $successful من $attempts اتصالاً.',
            'Diagnostics complete: $successful of $attempts TCP connections succeeded.',
          );
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          tcpLatencyResult = tr(
            'تعذر إكمال فحص الاتصال: $error',
            'Could not complete the connection test: $error',
          );
        });
      }
    } finally {
      if (mounted) setState(() => testingTcpLatency = false);
    }
  }

  Future<void> runUdpDnsDiagnostics() async {
    if (testingUdpDnsDiagnostics) return;

    final service = UdpDnsDiagnosticsService();
    udpDnsDiagnosticsService = service;
    setState(() {
      testingUdpDnsDiagnostics = true;
      udpDnsDiagnosticsProgress = 0;
      udpDnsDiagnosticsStatus = tr(
        'يتم إرسال استعلامات DNS عبر UDP إلى ثلاثة خوادم...',
        'Sending UDP DNS queries to three resolvers...',
      );
      udpDnsEndpointResults = <UdpDnsEndpointResult>[];
    });

    try {
      final results = await service.run(
        onProgress: (completed, total) {
          if (!mounted) return;
          setState(() {
            udpDnsDiagnosticsProgress = total == 0 ? 0 : completed / total;
          });
        },
      );
      if (mounted) {
        final responses = results.fold<int>(
          0,
          (total, result) => total + result.stats.responses,
        );
        final attempts = results.fold<int>(
          0,
          (total, result) => total + result.stats.attempts,
        );
        setState(() {
          udpDnsEndpointResults = results;
          udpDnsDiagnosticsStatus = tr(
            'اكتمل فحص DNS: وصلت $responses استجابة من أصل $attempts.',
            'DNS diagnostics complete: $responses of $attempts responses received.',
          );
        });
      }
    } on UdpDnsDiagnosticsCancelled {
      if (mounted) {
        setState(() {
          udpDnsDiagnosticsStatus = tr('تم إلغاء فحص UDP/DNS.', 'UDP/DNS test cancelled.');
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          udpDnsDiagnosticsStatus = tr(
            'تعذر إكمال فحص UDP/DNS: $error',
            'Could not complete the UDP/DNS test: $error',
          );
        });
      }
    } finally {
      if (identical(udpDnsDiagnosticsService, service)) {
        udpDnsDiagnosticsService = null;
      }
      if (mounted) {
        setState(() => testingUdpDnsDiagnostics = false);
      }
    }
  }

  void cancelUdpDnsDiagnostics() {
    udpDnsDiagnosticsService?.cancel();
  }

  String _internetSpeedProgressLabel(InternetSpeedTestProgress progress) {
    final live = progress.currentMbps == null
        ? ''
        : ' · ${progress.currentMbps!.toStringAsFixed(1)} Mbps';
    return switch (progress.stage) {
      InternetSpeedTestStage.latency => tr(
          'قياس زمن استجابة HTTP (${progress.completedUnits}/${progress.totalUnits})',
          'Measuring HTTP response time (${progress.completedUnits}/${progress.totalUnits})',
        ),
      InternetSpeedTestStage.download => tr('سرعة التنزيل$live', 'Download speed$live'),
      InternetSpeedTestStage.upload => tr('سرعة الرفع$live', 'Upload speed$live'),
    };
  }

  String _formatInternetSpeedData(int bytes) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MiB';
  }

  Future<void> runInternetSpeedTest() async {
    if (testingInternetSpeed) return;
    final profile = selectedInternetSpeedProfile;
    final consent = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('تأكيد اختبار سرعة الإنترنت', 'Confirm internet speed test')),
        content: Text(tr(
          'سيتم فحص الاتصال عبر خوادم Cloudflare. حجم بيانات الاختبار في هذا الاختيار يصل إلى ${profile.maximumTransferMiB.toStringAsFixed(0)} MiB (تنزيل ورفع)، وقد يكون استهلاك الشبكة أعلى قليلاً بسبب الترويسات والاتصال. قد يستهلك باقة الهاتف. سيرسل التطبيق بيانات اختبار عشوائية فقط، وليس ملفاتك. توضح Cloudflare أن نتائج الاختبار تُجمع لتحليل جودة الاتصال. هل توافق على بدء الفحص؟',
          'This test uses Cloudflare edge servers. The selected test sends up to ${profile.maximumTransferMiB.toStringAsFixed(0)} MiB of payload in total (download plus upload). Actual network usage can be slightly higher due to connection and protocol overhead, and may use mobile data. The app sends generated test bytes, not your files. Cloudflare states that speed-test measurements are collected for aggregated connection-quality insights. Continue?',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr('إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr('موافق وابدأ', 'Agree and start')),
          ),
        ],
      ),
    );
    if (consent != true || !mounted) return;

    final service = InternetSpeedTestService();
    internetSpeedTestService = service;
    setState(() {
      testingInternetSpeed = true;
      internetSpeedProgress = 0;
      internetSpeedStatus = tr('جاري تهيئة الاختبار...', 'Preparing the speed test...');
      internetSpeedResult = null;
    });

    try {
      final result = await service.run(
        profile: profile,
        onProgress: (progress) {
          if (!mounted) return;
          setState(() {
            internetSpeedProgress = progress.overallProgress.clamp(0.0, 1.0).toDouble();
            internetSpeedStatus = _internetSpeedProgressLabel(progress);
          });
        },
      );
      if (!mounted) return;
      setState(() {
        internetSpeedResult = result;
        internetSpeedProgress = 1;
        internetSpeedStatus = tr('اكتمل اختبار السرعة.', 'Speed test completed.');
      });
    } on InternetSpeedTestCancelled {
      if (mounted) {
        setState(() {
          internetSpeedStatus = tr('تم إيقاف الاختبار.', 'Speed test cancelled.');
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          internetSpeedStatus = tr(
            'تعذر إكمال الاختبار: $error',
            'Speed test failed: $error',
          );
        });
      }
    } finally {
      internetSpeedTestService = null;
      if (mounted) setState(() => testingInternetSpeed = false);
    }
  }

  void cancelInternetSpeedTest() {
    internetSpeedTestService?.cancel();
  }

  Widget buildInternetSpeedTestCard() {
    final result = internetSpeedResult;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: panelColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.speed, color: accentColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tr('اختبار سرعة الإنترنت', 'Internet speed test'),
                style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w800),
              ),
            ),
            Text(
              'Cloudflare',
              style: TextStyle(color: mutedTextColor, fontSize: 10, fontWeight: FontWeight.w700),
            ),
          ]),
          const SizedBox(height: 6),
          Text(
            tr(
              'يقيس سرعة التنزيل والرفع الفعلية وزمن استجابة HTTP على الاتصال الحالي. لا يقرأ سرعة البرج ولا يغيّر إعدادات الشبكة.',
              'Measures real download and upload throughput plus HTTP response time on the active connection. It does not measure tower speed or change network settings.',
            ),
            style: TextStyle(color: mutedTextColor, fontSize: 11, height: 1.45),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<InternetSpeedTestProfile>(
            value: selectedInternetSpeedProfile,
            decoration: InputDecoration(
              labelText: tr('حجم الاختبار', 'Test size'),
              border: const OutlineInputBorder(),
            ),
            items: InternetSpeedTestProfile.values
                .map((profile) => DropdownMenuItem(
                      value: profile,
                      child: Text(profile.label(isEnglish)),
                    ))
                .toList(),
            onChanged: testingInternetSpeed
                ? null
                : (value) {
                    if (value != null) {
                      setState(() => selectedInternetSpeedProfile = value);
                    }
                  },
          ),
          const SizedBox(height: 8),
          Text(
            tr(
              'حجم بيانات الاختبار: حتى ${selectedInternetSpeedProfile.maximumTransferMiB.toStringAsFixed(0)} MiB، مع زيادة بسيطة محتملة بسبب بروتوكول الاتصال. لن يبدأ النقل إلا بعد موافقتك.',
              'Test payload: up to ${selectedInternetSpeedProfile.maximumTransferMiB.toStringAsFixed(0)} MiB. Actual network usage may be slightly higher due to protocol overhead. No transfer starts until you confirm.',
            ),
            style: TextStyle(color: mutedTextColor, fontSize: 10, height: 1.4),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: testingInternetSpeed ? null : runInternetSpeedTest,
                icon: testingInternetSpeed
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.play_arrow),
                label: Text(tr('ابدأ اختبار السرعة', 'Start speed test')),
              ),
            ),
            if (testingInternetSpeed) ...[
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: tr('إيقاف الاختبار', 'Stop test'),
                onPressed: cancelInternetSpeedTest,
                icon: const Icon(Icons.stop),
              ),
            ],
          ]),
          if (testingInternetSpeed || internetSpeedStatus.isNotEmpty) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: internetSpeedProgress,
              minHeight: 6,
              borderRadius: BorderRadius.circular(8),
            ),
            const SizedBox(height: 7),
            Text(
              internetSpeedStatus,
              style: TextStyle(color: accentColor, fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ],
          if (result != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(
                  avatar: const Icon(Icons.download, size: 16),
                  label: Text('${result.downloadMbps.toStringAsFixed(2)} Mbps'),
                ),
                Chip(
                  avatar: const Icon(Icons.upload, size: 16),
                  label: Text('${result.uploadMbps.toStringAsFixed(2)} Mbps'),
                ),
                Chip(
                  avatar: const Icon(Icons.timer_outlined, size: 16),
                  label: Text('${result.httpLatencyMs.toStringAsFixed(1)} ms HTTP'),
                ),
                Chip(
                  avatar: const Icon(Icons.swap_vert, size: 16),
                  label: Text('${result.httpVariationMs.toStringAsFixed(1)} ms variation'),
                ),
              ],
            ),
            Text(
              tr(
                'البيانات المنقولة: تنزيل ${_formatInternetSpeedData(result.downloadedBytes)} · رفع ${_formatInternetSpeedData(result.uploadedBytes)} · المدة ${(result.totalDuration.inMilliseconds / 1000).toStringAsFixed(1)} ثانية.',
                'Transferred: ${_formatInternetSpeedData(result.downloadedBytes)} down · ${_formatInternetSpeedData(result.uploadedBytes)} up · duration ${(result.totalDuration.inMilliseconds / 1000).toStringAsFixed(1)} s.',
              ),
              style: TextStyle(color: mutedTextColor, fontSize: 10, height: 1.5),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            tr(
              'ملاحظة: زمن HTTP ليس Ping من ICMP. تقدير الرفع يشمل انتظار ترويسة رد الخادم، لذلك قد يكون أقل من سرعة خط الرفع الصافية. التذبذب هنا محسوب من عينات HTTP، وفقدان الحزم يحتاج اختباراً منفصلاً.',
              'Note: HTTP response time is not ICMP ping. Upload throughput includes waiting for the server response headers and may therefore be lower than the raw uplink rate. Variation is calculated from HTTP samples; packet loss requires a separate test.',
            ),
            style: TextStyle(color: mutedTextColor, fontSize: 10, height: 1.4),
          ),
        ],
      ),
    );
  }

  Future<void> refreshConnectedWifiInfo() async {
    if (refreshingConnectedWifi) return;
    setState(() {
      refreshingConnectedWifi = true;
      connectedWifiError = '';
    });
    try {
      final raw = await platform.invokeMethod('getConnectedWifiInfo');
      final info = ConnectedWifiInfo.fromPlatform(raw);
      if (!mounted) return;
      setState(() => connectedWifiInfo = info);
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() {
          connectedWifiError = tr(
            'تعذر قراءة معلومات اتصال Wi-Fi: ${error.message ?? error.code}',
            'Could not read connected Wi-Fi details: ${error.message ?? error.code}',
          );
        });
      }
    } catch (error) {
      if (mounted) setState(() => connectedWifiError = error.toString());
    } finally {
      if (mounted) setState(() => refreshingConnectedWifi = false);
    }
  }

  Future<void> scanWifiNetworks() async {
    if (scanningWifi) return;
    setState(() {
      scanningWifi = true;
      wifiScanStatus = tr('جاري طلب مسح شبكات Wi-Fi...', 'Requesting a Wi-Fi scan...');
    });
    try {
      var locationStatus = await Permission.locationWhenInUse.status;
      if (!locationStatus.isGranted) {
        locationStatus = await Permission.locationWhenInUse.request();
      }
      if (!locationStatus.isGranted) {
        throw Exception(tr(
          'يلزم إذن الموقع حتى يسمح أندرويد بقراءة نتائج مسح Wi-Fi.',
          'Android requires location permission to read Wi-Fi scan results.',
        ));
      }
      final locationServiceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!locationServiceEnabled) {
        throw Exception(tr(
          'فعّل خدمة الموقع في إعدادات الهاتف حتى يتمكن أندرويد من مسح شبكات Wi-Fi.',
          'Enable Android Location services before scanning nearby Wi-Fi networks.',
        ));
      }

      final raw = await platform.invokeMethod('scanWifiNetworks');
      if (raw is! Map) throw Exception('Invalid Wi-Fi scan response');
      final enabled = raw['wifiEnabled'] == true;
      final requested = raw['scanRequested'] == true;
      final completed = raw['scanCompleted'] == true;
      final resultsUpdated = raw['scanResultsUpdated'] == true;
      final scanOutcome = WifiScanFreshness.classify(
        wifiEnabled: enabled,
        scanRequested: requested,
        scanCompleted: completed,
        scanResultsUpdated: resultsUpdated,
      );
      final rawNetworks = raw['networks'];
      final results = rawNetworks is List
          ? rawNetworks.whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item)).toList()
          : <Map<String, dynamic>>[];
      results.sort((a, b) =>
          ((b['levelDbm'] as num?)?.toInt() ?? -127)
              .compareTo((a['levelDbm'] as num?)?.toInt() ?? -127));

      if (!mounted) return;
      setState(() {
        wifiNetworks = results;
        final freshnessMessage = WifiScanFreshness.describe(
          scanOutcome,
          english: AppPreferences.english.value,
        );
        wifiScanStatus = results.isEmpty && enabled
            ? '$freshnessMessage ${tr('لم يتم إرجاع شبكات؛ تحقق من صلاحية الموقع وتشغيل Wi-Fi.', 'No networks were returned; check Location permission and Wi-Fi state.')}'
            : freshnessMessage;
      });
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() {
          wifiScanStatus = tr(
            'تعذر مسح Wi-Fi: ${error.message ?? error.code}',
            'Wi-Fi scan failed: ${error.message ?? error.code}',
          );
        });
      }
    } catch (error) {
      if (mounted) setState(() => wifiScanStatus = error.toString());
    } finally {
      if (mounted) setState(() => scanningWifi = false);
    }
  }

  int? get recommendedWifi24Channel =>
      WifiChannelAnalyzer.recommendChannel(
        networks: wifiNetworks,
        band: WifiChannelAnalyzer.band24Ghz,
      );

  int? get recommendedWifi5Channel =>
      WifiChannelAnalyzer.recommendChannel(
        networks: wifiNetworks,
        band: WifiChannelAnalyzer.band5Ghz,
      );

  int? get recommendedWifi6Channel =>
      WifiChannelAnalyzer.recommendChannel(
        networks: wifiNetworks,
        band: WifiChannelAnalyzer.band6Ghz,
      );

  Widget buildConnectedWifiSummary() {
    final info = connectedWifiInfo;
    final unavailable = tr('غير متاح من الجهاز', 'Not reported by device');
    final standard = info == null
        ? null
        : WifiNetworkMetadata.standardLabel(
            info.wifiStandardCode,
            info.band ?? '',
            english: isEnglish,
          );
    final hasTxRx = info?.txLinkSpeedMbps != null || info?.rxLinkSpeedMbps != null;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: subPanelColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.router_outlined, color: accentColor, size: 19),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                tr('اتصال Wi-Fi الحالي', 'Current Wi-Fi connection'),
                style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w800),
              ),
            ),
            IconButton(
              tooltip: tr('تحديث معلومات الاتصال', 'Refresh connection details'),
              visualDensity: VisualDensity.compact,
              onPressed: refreshingConnectedWifi ? null : refreshConnectedWifiInfo,
              icon: refreshingConnectedWifi
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
            ),
          ]),
          if (connectedWifiError.isNotEmpty)
            Text(connectedWifiError, style: TextStyle(color: mutedTextColor, fontSize: 11))
          else if (info == null)
            Text(
              tr('اضغط تحديث لقراءة بيانات الاتصال الفعلي.', 'Tap refresh to read the active Wi-Fi connection.'),
              style: TextStyle(color: mutedTextColor, fontSize: 11),
            )
          else if (!info.connected)
            Text(
              tr('الهاتف غير متصل حالياً بشبكة Wi-Fi.', 'The phone is not currently connected to Wi-Fi.'),
              style: TextStyle(color: mutedTextColor, fontSize: 11),
            )
          else ...[
            Text(
              info.ssid ?? tr('اسم الشبكة مخفي أو غير متاح', 'SSID hidden or unavailable'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 7),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (info.band != null)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(info.band!),
                  ),
                if (info.channel != null)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text('CH ${info.channel}'),
                  ),
                if (info.frequencyMhz != null)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text('${info.frequencyMhz} MHz'),
                  ),
                if (info.rssiDbm != null)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text('RSSI ${info.rssiDbm} dBm'),
                  ),
                if (standard != null)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(standard),
                  ),
              ],
            ),
            if (hasTxRx) ...[
              const SizedBox(height: 5),
              Text(
                '${tr('معدل الربط اللاسلكي', 'Wi-Fi link rate')}: '
                'TX ${info.txLinkSpeedMbps?.toString() ?? '—'} Mbps · '
                'RX ${info.rxLinkSpeedMbps?.toString() ?? '—'} Mbps',
                style: TextStyle(color: primaryTextColor, fontSize: 11),
              ),
            ] else if (info.linkSpeedMbps != null) ...[
              const SizedBox(height: 5),
              Text(
                '${tr('معدل الربط', 'Link rate')}: ${info.linkSpeedMbps} Mbps',
                style: TextStyle(color: primaryTextColor, fontSize: 11),
              ),
            ],
            const SizedBox(height: 5),
            Text(
              '${tr('البوابة الافتراضية', 'Default gateway')}: ${info.gatewayAddress ?? unavailable}',
              style: TextStyle(color: mutedTextColor, fontSize: 11),
            ),
            const SizedBox(height: 6),
            Text(
              tr(
                'معدل TX/RX هو سرعة الربط بين الهاتف والراوتر، وليس سرعة الإنترنت الفعلية. استخدم اختبار السرعة لقياس التنزيل والرفع.',
                'TX/RX is the negotiated phone-to-router link rate, not actual internet throughput. Use the speed test for download/upload measurements.',
              ),
              style: TextStyle(color: mutedTextColor, fontSize: 10, height: 1.35),
            ),
          ],
        ],
      ),
    );
  }

  Widget buildWifiAnalyzerCard() {
    final suggested5GhzChannel = recommendedWifi5Channel;
    final suggested5GhzAnnotation = suggested5GhzChannel == null
        ? ''
        : WifiChannelAnalyzer.requiresTpc(suggested5GhzChannel)
            ? ' · DFS/TPC'
            : WifiChannelAnalyzer.requiresDfs(suggested5GhzChannel)
                ? ' · DFS'
                : '';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: panelColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.wifi, color: accentColor),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('محلل شبكات Wi-Fi', 'Wi-Fi analyzer'),
                style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w800))),
            Text('${wifiNetworks.length}', style: TextStyle(color: accentColor, fontWeight: FontWeight.bold)),
          ]),
          const SizedBox(height: 6),
          Text(
            tr(
              'يعرض نتائج مسح أندرويد ويقترح قنوات ضمن نطاقات العراق التنظيمية، مع تقدير التداخل حسب عرض القناة وقوة الإشارة.',
              'Shows Android scan results and suggests channels within Iraq regulatory bands, estimating overlap from channel width and signal strength.',
            ),
            style: TextStyle(color: mutedTextColor, fontSize: 11, height: 1.4),
          ),
          const SizedBox(height: 7),
          Text(
            tr(
              'تنظيم العراق (CMC 122/ق/2025): نطاقات 5150–5350 و5470–5725 MHz للاستخدام الداخلي؛ نطاق 5470–5725 يتطلب DFS وTPC؛ و5725–5875 داخلي وخارجي. نطاق 6 GHz ‏5945–6425 MHz للاستخدام الداخلي فقط. تحقق من إعدادات البلد والراوتر.',
              'Iraq CMC regulation 122/q/2025: 5150–5350 and 5470–5725 MHz are indoor ranges; 5470–5725 requires DFS and TPC; 5725–5875 is indoor/outdoor. 6 GHz (5945–6425 MHz) is indoor-only. Check the router country and regulatory settings.',
            ),
            style: TextStyle(color: mutedTextColor, fontSize: 10, height: 1.35),
          ),
          const SizedBox(height: 9),
          buildConnectedWifiSummary(),
          const SizedBox(height: 9),
          ElevatedButton.icon(
            onPressed: scanningWifi
                ? null
                : () {
                    refreshConnectedWifiInfo();
                    scanWifiNetworks();
                  },
            icon: scanningWifi
                ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.radar),
            label: Text(tr('مسح الشبكات المحيطة', 'Scan nearby networks')),
          ),
          if (wifiScanStatus.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(wifiScanStatus, style: TextStyle(color: mutedTextColor, fontSize: 11)),
          ],
          if (wifiNetworks.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (recommendedWifi24Channel != null)
                  Chip(
                    avatar: const Icon(Icons.wifi, size: 15),
                    label: Text(tr('أفضل 2.4 GHz: قناة $recommendedWifi24Channel',
                        'Suggested 2.4 GHz: channel $recommendedWifi24Channel')),
                  ),
                if (suggested5GhzChannel != null)
                  Chip(
                    avatar: const Icon(Icons.wifi, size: 15),
                    label: Text(tr(
                      'أفضل 5 GHz: قناة $suggested5GhzChannel$suggested5GhzAnnotation',
                      'Suggested 5 GHz: channel $suggested5GhzChannel$suggested5GhzAnnotation',
                    )),
                  ),
                if (recommendedWifi6Channel != null)
                  Chip(
                    avatar: const Icon(Icons.wifi, size: 15),
                    label: Text(tr('أفضل 6 GHz: قناة $recommendedWifi6Channel',
                        'Suggested 6 GHz: channel $recommendedWifi6Channel')),
                  ),
              ],
            ),
            const Divider(height: 18),
            ...wifiNetworks.take(20).map((network) {
              final ssid = network['ssid']?.toString() ?? tr('شبكة مخفية', 'Hidden network');
              final band = network['band']?.toString() ?? '—';
              final channel = network['channel']?.toString() ?? '—';
              final frequency = network['frequencyMhz']?.toString() ?? '—';
              final channelWidth = network['channelWidthLabel']?.toString() ??
                  '${network['channelWidthMhz'] ?? 20} MHz';
              final standardCode = (network['wifiStandardCode'] as num?)?.toInt();
              final standard = WifiNetworkMetadata.standardLabel(
                standardCode,
                band,
                english: isEnglish,
              );
              final level = (network['levelDbm'] as num?)?.toInt();
              final capabilities = network['capabilities']?.toString() ?? '';
              final security = WifiNetworkMetadata.securityLabel(
                capabilities,
                english: isEnglish,
              );
              final securityAssessment =
                  WifiSecurityAdvisor.evaluate(capabilities);
              final securityColor = switch (securityAssessment.level) {
                WifiSecurityLevel.strong => const Color(0xFF16A34A),
                WifiSecurityLevel.protected ||
                WifiSecurityLevel.transition ||
                WifiSecurityLevel.enhancedOpen => const Color(0xFFF59E0B),
                WifiSecurityLevel.legacyWeak ||
                WifiSecurityLevel.open => const Color(0xFFDC2626),
                WifiSecurityLevel.unknown => mutedTextColor,
              };
              final signalColor = level == null
                  ? mutedTextColor
                  : level >= -60
                      ? const Color(0xFF16A34A)
                      : level >= -75
                          ? const Color(0xFFF59E0B)
                          : const Color(0xFFDC2626);
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.wifi, color: signalColor),
                title: Text(ssid, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w700)),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$band · CH $channel · $frequency MHz · $channelWidth · $standard · $security${capabilities.isEmpty ? '' : ' · $capabilities'}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: mutedTextColor, fontSize: 10),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(Icons.shield_outlined, size: 12, color: securityColor),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            '${securityAssessment.label(english: isEnglish)} · ${securityAssessment.recommendation(english: isEnglish)}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: securityColor,
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                trailing: Text(level == null ? '—' : '$level dBm',
                    style: TextStyle(color: accentColor, fontSize: 11, fontWeight: FontWeight.bold)),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget buildToolsTab() {
    final cardDecoration = BoxDecoration(
      color: panelColor,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: accentColor.withValues(alpha: 0.25)),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        Text(
          tr('أدوات المهندس', 'Engineering tools'),
          style: TextStyle(color: primaryTextColor, fontSize: 20, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 4),
        Text(
          tr('حاسبات ترددات وتشخيص أولي للشبكة', 'Frequency calculators and basic network diagnostics'),
          style: TextStyle(color: mutedTextColor, fontSize: 12),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: cardDecoration,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.analytics_outlined, color: accentColor),
                const SizedBox(width: 8),
                Text(tr('التشخيص الذكي للإشارة', 'Signal diagnostics'),
                    style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 10),
              Text(signalDiagnosis, style: TextStyle(color: mutedTextColor, height: 1.55)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: cardDecoration,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.cell_tower, color: accentColor),
                const SizedBox(width: 8),
                Text(tr('حاسبة EARFCN / NR-ARFCN', 'EARFCN / NR-ARFCN calculator'),
                    style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                value: channelCalculatorMode,
                decoration: InputDecoration(
                  labelText: tr('نوع القناة', 'Channel type'),
                  border: const OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem(value: 0, child: Text('LTE EARFCN')),
                  DropdownMenuItem(value: 1, child: Text('5G NR-ARFCN')),
                ],
                onChanged: (value) {
                  if (value != null) setState(() {
                    channelCalculatorMode = value;
                    channelResult = '';
                  });
                },
              ),
              if (channelCalculatorMode == 0) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  value: lteChannelDirection,
                  decoration: InputDecoration(
                    labelText: tr('اتجاه التردد', 'Frequency direction'),
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    DropdownMenuItem(value: 0, child: Text(tr('التنزيل DL', 'Downlink (DL)'))),
                    DropdownMenuItem(value: 1, child: Text(tr('الرفع UL', 'Uplink (UL)'))),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() {
                      lteChannelDirection = value;
                      channelResult = '';
                    });
                  },
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: channelInput,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: tr('رقم القناة', 'Channel number'),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: calculateChannelFrequency,
                icon: const Icon(Icons.calculate_outlined),
                label: Text(tr('احسب التردد', 'Calculate frequency')),
              ),
              if (channelResult.isNotEmpty) ...[
                const SizedBox(height: 10),
                SelectableText(channelResult, style: TextStyle(color: accentColor, height: 1.5, fontWeight: FontWeight.w700)),
              ],
              const SizedBox(height: 8),
              Text(
                tr('تحويل LTE يدعم DL وUL للنطاقات B1/B3/B7/B8/B20/B28 وTDD للنطاقات B38/B40/B41/B42/B43. تحويل NR يستخدم جدول التردد العالمي.',
                  'LTE conversion supports DL and UL for B1/B3/B7/B8/B20/B28 and shared TDD channels for B38/B40/B41/B42/B43. NR uses the global NR-ARFCN raster.'),
                style: TextStyle(color: mutedTextColor, fontSize: 11, height: 1.45),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: cardDecoration,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.waves, color: accentColor),
                const SizedBox(width: 8),
                Text(tr('حاسبة فقدان المسار الحر', 'Free-space path loss calculator'),
                    style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 10),
              TextField(
                controller: distanceInput,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: tr('المسافة', 'Distance'),
                  suffixText: 'km',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 9),
              TextField(
                controller: frequencyInput,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: tr('التردد', 'Frequency'),
                  suffixText: 'MHz',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: calculatePathLoss,
                icon: const Icon(Icons.calculate_outlined),
                label: Text(tr('احسب فقدان المسار', 'Calculate path loss')),
              ),
              if (pathLossResult.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(pathLossResult, style: TextStyle(color: accentColor, fontWeight: FontWeight.w800)),
              ],
              const SizedBox(height: 6),
              Text(
                tr('هذه معادلة الفضاء الحر FSPL، ولا تشمل خسائر المباني أو التضاريس أو الهوائيات.',
                  'FSPL is a free-space estimate; it excludes buildings, terrain, antenna gains, and other real-world losses.'),
                style: TextStyle(color: mutedTextColor, fontSize: 11, height: 1.45),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: cardDecoration,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.network_ping, color: accentColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr('تشخيص زمن الاتصال متعدد الوجهات', 'Multi-endpoint connection diagnostics'),
                    style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w800),
                  ),
                ),
              ]),
              const SizedBox(height: 6),
              Text(
                tr(
                  'يفحص اتصال TCP إلى Cloudflare وGoogle وQuad9، بثلاث محاولات لكل خادم. يعرض المتوسط والأدنى والأعلى وتذبذب القراءات ونسبة نجاح الاتصال. هذا ليس Ping من نوع ICMP ولا اختبار سرعة تنزيل أو رفع.',
                  'Tests TCP connections to Cloudflare, Google and Quad9, with three attempts per endpoint. Shows average, minimum, maximum, average variation and connection success rate. This is not ICMP ping or a download/upload speed test.',
                ),
                style: TextStyle(color: mutedTextColor, fontSize: 11, height: 1.45),
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: testingTcpLatency ? null : runTcpLatencyTest,
                icon: testingTcpLatency
                    ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.play_arrow),
                label: Text(tr('ابدأ فحص الشبكة', 'Run network diagnostics')),
              ),
              if (tcpLatencyResult.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(tcpLatencyResult, style: TextStyle(color: accentColor, height: 1.5, fontWeight: FontWeight.w600)),
              ],
              if (tcpEndpointResults.isNotEmpty) ...[
                const SizedBox(height: 10),
                ...tcpEndpointResults.map((result) {
                  final stats = result.stats;
                  final average = stats.averageMs;
                  final variation = stats.averageVariationMs;
                  return Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: subPanelColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: accentColor.withValues(alpha: 0.18)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                result.endpoint.label(isEnglish),
                                style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w800),
                              ),
                            ),
                            Text(
                              '${stats.successes}/${stats.attempts}',
                              style: TextStyle(
                                color: stats.successes == stats.attempts ? const Color(0xFF16A36A) : accentColor,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '${result.endpoint.host}:${result.endpoint.port}',
                          style: TextStyle(color: mutedTextColor, fontSize: 10),
                        ),
                        const SizedBox(height: 7),
                        if (average == null)
                          Text(
                            tr('تعذر إنشاء اتصال بهذا الخادم في المحاولات الثلاث.', 'All three connection attempts failed.'),
                            style: TextStyle(color: mutedTextColor, fontSize: 12),
                          )
                        else
                          Wrap(
                            spacing: 7,
                            runSpacing: 6,
                            children: [
                              Chip(
                                label: Text('${tr('المتوسط', 'Avg')}: ${average.toStringAsFixed(1)} ms'),
                                visualDensity: VisualDensity.compact,
                              ),
                              Chip(
                                label: Text('${tr('الأدنى', 'Min')}: ${stats.minimumMs} ms'),
                                visualDensity: VisualDensity.compact,
                              ),
                              Chip(
                                label: Text('${tr('الأعلى', 'Max')}: ${stats.maximumMs} ms'),
                                visualDensity: VisualDensity.compact,
                              ),
                              Chip(
                                label: Text('${tr('التذبذب', 'Variation')}: ${variation == null ? '—' : '${variation.toStringAsFixed(1)} ms'}'),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                      ],
                    ),
                  );
                }),
              ],
              const Divider(height: 24),
              Row(children: [
                Icon(Icons.dns_outlined, color: accentColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr('فحص استجابات DNS عبر UDP', 'UDP DNS response diagnostics'),
                    style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w800),
                  ),
                ),
              ]),
              const SizedBox(height: 6),
              Text(
                tr(
                  'يرسل 8 استعلامات DNS عبر UDP/53 إلى Cloudflare وGoogle وQuad9، ويقيس الردود الواصلة وغير الواصلة وزمن الاستجابة. هذه نسبة فقد استجابات DNS فقط، وليست قياساً عاماً لفقدان حزم IP أو Ping؛ وقد يؤثر حجب UDP/53 أو تقييد الخادم في النتيجة.',
                  'Sends 8 DNS queries over UDP/53 to Cloudflare, Google and Quad9 and measures received/missing replies and response time. This is DNS-response loss only, not general IP packet loss or ICMP ping; UDP/53 filtering or resolver rate limits can affect results.',
                ),
                style: TextStyle(color: mutedTextColor, fontSize: 11, height: 1.45),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: testingUdpDnsDiagnostics ? null : runUdpDnsDiagnostics,
                      icon: testingUdpDnsDiagnostics
                          ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.play_arrow),
                      label: Text(tr('ابدأ فحص UDP/DNS', 'Run UDP/DNS test')),
                    ),
                  ),
                  if (testingUdpDnsDiagnostics) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: tr('إلغاء الفحص', 'Cancel test'),
                      onPressed: cancelUdpDnsDiagnostics,
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ],
              ),
              if (testingUdpDnsDiagnostics) ...[
                const SizedBox(height: 8),
                LinearProgressIndicator(value: udpDnsDiagnosticsProgress),
                const SizedBox(height: 4),
                Text(
                  '${(udpDnsDiagnosticsProgress * 100).round()}%',
                  style: TextStyle(color: mutedTextColor, fontSize: 11),
                ),
              ],
              if (udpDnsDiagnosticsStatus.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  udpDnsDiagnosticsStatus,
                  style: TextStyle(color: accentColor, height: 1.5, fontWeight: FontWeight.w600),
                ),
              ],
              if (udpDnsEndpointResults.isNotEmpty) ...[
                const SizedBox(height: 10),
                ...udpDnsEndpointResults.map((result) {
                  final stats = result.stats;
                  final average = stats.averageResponseMs;
                  final loss = stats.responseLossPercent;
                  final healthy = stats.unanswered == 0 &&
                      stats.dnsErrors == 0 &&
                      stats.transportErrors == 0;
                  return Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: subPanelColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: accentColor.withValues(alpha: 0.18)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                result.endpoint.label(isEnglish),
                                style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w800),
                              ),
                            ),
                            Text(
                              '${stats.responses}/${stats.networkAttempts}',
                              style: TextStyle(
                                color: healthy ? const Color(0xFF16A36A) : accentColor,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '${result.endpoint.host}:53/UDP',
                          style: TextStyle(color: mutedTextColor, fontSize: 10),
                        ),
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 7,
                          runSpacing: 6,
                          children: [
                            Chip(
                              label: Text('${tr('ردود غير واصلة', 'No reply')}: ${stats.unanswered}/${stats.networkAttempts}'),
                              visualDensity: VisualDensity.compact,
                            ),
                            Chip(
                              label: Text('${tr('فقد الردود', 'Response loss')}: ${loss == null ? '—' : '${loss.toStringAsFixed(1)}%'}'),
                              visualDensity: VisualDensity.compact,
                            ),
                            Chip(
                              label: Text('${tr('متوسط الاستجابة', 'Avg response')}: ${average == null ? '—' : '${average.toStringAsFixed(1)} ms'}'),
                              visualDensity: VisualDensity.compact,
                            ),
                            if (stats.dnsErrors > 0)
                              Chip(
                                label: Text('${tr('أخطاء DNS', 'DNS errors')}: ${stats.dnsErrors}'),
                                visualDensity: VisualDensity.compact,
                              ),
                            if (stats.transportErrors > 0)
                              Chip(
                                label: Text('${tr('أخطاء النقل المحلية', 'Local transport errors')}: ${stats.transportErrors}'),
                                visualDensity: VisualDensity.compact,
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        buildInternetSpeedTestCard(),
        const SizedBox(height: 12),
        buildWifiAnalyzerCard(),
      ],
    );
  }

  Widget _graphLegend(Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 5),
      Text(label, style: TextStyle(color: mutedTextColor, fontSize: 10)),
    ],
  );

  Widget buildNetworkTab() {
    return RefreshIndicator(
      onRefresh: getSignal,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('مراقبة الشبكة الخلوية', 'Mobile network monitor'),
                        style: TextStyle(color: primaryTextColor, fontSize: 20, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 3),
                    Text(tr('قراءات الهاتف والخلية المتصل بها', 'Live phone and serving-cell measurements'),
                        style: TextStyle(color: mutedTextColor, fontSize: 12)),
                  ],
                ),
              ),
              Column(
                children: [
                  Text(tr('تلقائي', 'Auto'), style: TextStyle(color: mutedTextColor, fontSize: 11)),
                  Switch(value: autoRefresh, onChanged: setAutoRefresh),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              metric('RSRP', latestRsrp, 'dBm', quality(latestRsrp, rsrp: true)),
              metric('RSRQ', latestRsrq, 'dB', tr('جودة القناة', 'Channel quality')),
              metric('SINR / RSSNR', latestSinr, 'dB', quality(latestSinr)),
              metric('RSSI', latestRssi, 'dBm', tr('قوة الاستقبال', 'Received signal')),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: panelColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: accentColor.withValues(alpha: 0.25)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('شريحة البيانات: قراءات LTE / NR المؤكدة عند آخر قراءة',
                        'Data SIM: verified LTE / NR at last reading'),
                    style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w800)),
                if (_latestVerifiedRadioReadings.isEmpty)
                  Text(tr('لا توجد قراءة مؤكدة لشريحة البيانات. لا يمكن استنتاج قراءة NR من حالة NSA.',
                          'No verified data-SIM reading. NR readings cannot be inferred from NSA status.'),
                      style: TextStyle(color: mutedTextColor, fontSize: 12)),
                for (final reading in _latestVerifiedRadioReadings)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(reading.radio, style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.bold)),
                        Text('RSRP: ${reading.rsrp ?? '—'} dBm · RSRQ: ${reading.rsrq ?? '—'} dB',
                            style: TextStyle(color: mutedTextColor, fontSize: 12)),
                        Text('SINR: ${reading.sinr ?? '—'} dB · Band: ${reading.band ?? '—'}',
                            style: TextStyle(color: mutedTextColor, fontSize: 12)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (latestSinr == null)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: panelColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accentColor.withValues(alpha: 0.25)),
              ),
              child: Text(
                tr(
                  'ملاحظة: يمكن قراءة SINR على LTE أيضاً. إذا بقيت — فهذا يعني أن الهاتف أو المودم لم يوفّر قيمة RSSNR عبر أندرويد؛ التطبيق لا يخمّن القراءة.',
                  'Note: SINR can also be read on LTE. If it stays as —, the phone or modem did not expose RSSNR to Android; the app will not invent a value.',
                ),
                style: TextStyle(color: mutedTextColor, fontSize: 12, height: 1.45),
              ),
            ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: panelColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: accentColor.withValues(alpha: 0.25)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.timeline, color: accentColor),
                  const SizedBox(width: 8),
                  Expanded(child: Text(tr('تغيّر قوة الإشارة', 'Signal history'),
                      style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w800))),
                  Text(tr('آخر 30 عينة', 'Last 30 samples'),
                      style: TextStyle(color: mutedTextColor, fontSize: 10)),
                ]),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 14,
                  children: [
                    _graphLegend(const Color(0xFF16A34A), 'RSRP'),
                    _graphLegend(const Color(0xFFF59E0B), 'SINR'),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 82,
                  child: CustomPaint(
                    painter: SignalHistoryPainter(
                      List<int>.from(signalHistory),
                      sinrValues: List<double>.from(sinrHistory),
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(tr('آخر قراءة: $signalUpdatedAt', 'Last reading: $signalUpdatedAt'),
                      style: TextStyle(color: mutedTextColor, fontSize: 11)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (signalErrorMessage != null)
            buildSignalErrorCard()
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: panelColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: accentColor.withValues(alpha: 0.25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(Icons.cell_tower, color: accentColor),
                    const SizedBox(width: 8),
                    Text(tr('تفاصيل الخلية الحالية', 'Serving cell details'),
                        style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 10),
                  SelectableText(
                    cellData,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.6,
                      color: isDark ? const Color(0xFF9DECCB) : const Color(0xFF176B4A),
                    ),
                  ),
                ],
              ),
            ),
          if (latestBand != null || latestEnbId != null)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: panelColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accentColor.withValues(alpha: 0.22)),
              ),
              child: Row(
                children: [
                  Expanded(child: Text('Band: ${latestBand ?? '—'}', style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w700))),
                  Expanded(child: Text('eNB ID: ${latestEnbId?.toString() ?? '—'}', style: TextStyle(color: mutedTextColor))),
                ],
              ),
            ),
          buildSimCards(),
          buildNeighborCells(),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: isReadingSignal ? null : getSignal,
                  icon: isReadingSignal
                      ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.refresh),
                  label: Text(tr('قراءة الإشارة الآن', 'Read signal now')),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                onPressed: copyReport,
                tooltip: tr('نسخ التقرير', 'Copy report'),
                icon: const Icon(Icons.copy),
              ),
              IconButton.filledTonal(
                onPressed: () => setState(() => selectedTab = 2),
                tooltip: tr('سجل القياسات', 'Measurement history'),
                icon: const Icon(Icons.history),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Color _signalMapColor(dynamic value) {
    final rsrp = (value as num?)?.toInt();
    if (rsrp == null) return Colors.grey;
    if (rsrp >= -90) return const Color(0xFF16A34A);
    if (rsrp >= -100) return const Color(0xFF84CC16);
    if (rsrp >= -110) return const Color(0xFFF59E0B);
    return const Color(0xFFDC2626);
  }

  List<CircleMarker> buildHeatmapCircles() {
    final circles = <CircleMarker>[];
    final seen = <String>{};
    for (final record in readingHistory) {
      final lat = record['latitude'];
      final lon = record['longitude'];
      if (lat is! num || lon is! num) continue;
      final key = '${lat.toStringAsFixed(5)},${lon.toStringAsFixed(5)}';
      if (!seen.add(key)) continue;
      final color = _signalMapColor(record['rsrp']);
      circles.add(CircleMarker(
        point: LatLng(lat.toDouble(), lon.toDouble()),
        radius: 23,
        useRadiusInMeter: false,
        color: color.withValues(alpha: 0.24),
        borderColor: color.withValues(alpha: 0.9),
        borderStrokeWidth: 1.5,
      ));
      if (circles.length >= 200) break;
    }
    return circles;
  }

  List<Polyline> buildDriveTestLines() {
    final samples = readingHistory.reversed.where((record) =>
      record['latitude'] is num && record['longitude'] is num
    ).toList();
    final lines = <Polyline>[];
    for (var i = 1; i < samples.length; i++) {
      final before = samples[i - 1];
      final after = samples[i];
      final start = LatLng(
        (before['latitude'] as num).toDouble(),
        (before['longitude'] as num).toDouble(),
      );
      final end = LatLng(
        (after['latitude'] as num).toDouble(),
        (after['longitude'] as num).toDouble(),
      );
      if ((start.latitude - end.latitude).abs() < 0.000001 &&
          (start.longitude - end.longitude).abs() < 0.000001) {
        continue;
      }
      lines.add(Polyline(
        points: [start, end],
        color: _signalMapColor(after['rsrp']),
        strokeWidth: 5,
        strokeCap: StrokeCap.round,
      ));
    }
    return lines;
  }

  Widget buildMapTab() {
    final currentFixForFrame = freshActualGpsPosition;
    final towerDistanceForFrame = approximateTowerDistance(currentFixForFrame, connectedTowerPosition);
    final gpsCount = readingHistory.where((item) =>
      item['latitude'] is num && item['longitude'] is num
    ).length;

    return Stack(
      children: [
        FlutterMap(
          options: MapOptions(
            initialCenter: currentPosition ?? const LatLng(33.3152, 44.3661),
            initialZoom: currentPosition == null ? 12.0 : 14.0,
          ),
          mapController: mapController,
          children: [
            TileLayer(
              urlTemplate: mapStyleIndex == 0
                  ? 'https://tile.openstreetmap.org/{z}/{x}/{y}.png'
                  : mapStyleIndex == 1
                      ? 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'
                      : 'https://tile.opentopomap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.example.abrj_iraq',
            ),
            RichAttributionWidget(
              attributions: [
                if (mapStyleIndex == 0)
                  TextSourceAttribution('© OpenStreetMap contributors'),
                if (mapStyleIndex == 1)
                  TextSourceAttribution('Tiles © Esri'),
                if (mapStyleIndex == 2)
                  TextSourceAttribution('© OpenTopoMap (CC-BY-SA)'),
                if (connectedTowerPosition != null)
                  TextSourceAttribution('Cell data © OpenCelliD (opencellid.org) · CC BY-SA 4.0'),
              ],
            ),
            if (showHeatmap)
              CircleLayer(circles: buildHeatmapCircles()),
            if (connectedTowerPosition != null && connectedTowerRangeMeters != null && connectedTowerRangeMeters! > 0)
              CircleLayer(
                circles: [
                  CircleMarker(
                    point: connectedTowerPosition!,
                    radius: connectedTowerRangeMeters!.toDouble(),
                    useRadiusInMeter: true,
                    color: Colors.redAccent.withValues(alpha: 0.10),
                    borderColor: Colors.redAccent.withValues(alpha: 0.55),
                    borderStrokeWidth: 1.5,
                  ),
                ],
              ),
            if (showDriveTest)
              PolylineLayer(polylines: buildDriveTestLines()),
            if (currentFixForFrame != null && connectedTowerPosition != null)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: [currentFixForFrame, connectedTowerPosition!],
                    color: accentColor,
                    strokeWidth: 4,
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                ...buildHistoryMarkers(),
                if (currentFixForFrame != null)
                  Marker(
                    point: currentFixForFrame,
                    width: 46,
                    height: 46,
                    child: Icon(Icons.my_location, color: accentColor, size: 34),
                  ),
                if (connectedTowerPosition != null)
                  Marker(
                    point: connectedTowerPosition!,
                    width: 52,
                    height: 58,
                    child: GestureDetector(
                      onTap: () {
                        final distance = connectedTowerDistanceMeters;
                        if (distance == null) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(
                            tr('آخر خلية مؤكدة · المسافة ', 'Last verified cell · distance ') + _formatTowerDistance(distance),
                          )),
                        );
                      },
                      child: const Icon(Icons.cell_tower, color: Colors.redAccent, size: 40),
                    ),
                  ),
              ],
            ),
          ],
        ),
        Positioned(
          left: 14,
          right: 14,
          top: 12,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Icon(Icons.map_outlined, color: accentColor),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          tr('مواقع القياسات المحفوظة', 'Saved measurement locations'),
                          style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text('$gpsCount',
                          style: TextStyle(color: accentColor, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      ChoiceChip(
                        selected: mapStyleIndex == 0,
                        label: Text(tr('الشوارع', 'Street')),
                        avatar: const Icon(Icons.map_outlined, size: 17),
                        onSelected: (_) => setState(() => mapStyleIndex = 0),
                      ),
                      ChoiceChip(
                        selected: mapStyleIndex == 1,
                        label: Text(tr('قمر صناعي', 'Satellite')),
                        avatar: const Icon(Icons.satellite_alt, size: 17),
                        onSelected: (_) => setState(() => mapStyleIndex = 1),
                      ),
                      ChoiceChip(
                        selected: mapStyleIndex == 2,
                        label: Text(tr('تضاريس', 'Terrain')),
                        avatar: const Icon(Icons.terrain, size: 17),
                        onSelected: (_) => setState(() => mapStyleIndex = 2),
                      ),
                      FilterChip(
                        selected: showHeatmap,
                        label: Text(tr('خريطة قوة الإشارة', 'Signal heatmap')),
                        avatar: const Icon(Icons.blur_on, size: 17),
                        onSelected: (value) => setState(() => showHeatmap = value),
                      ),
                      FilterChip(
                        selected: showDriveTest,
                        label: Text(tr('مسار القيادة', 'Drive test path')),
                        avatar: const Icon(Icons.route, size: 17),
                        onSelected: (value) => setState(() => showDriveTest = value),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      FilledButton.icon(
                        onPressed: locatingConnectedTower ? null : _lookupConnectedTower,
                        icon: locatingConnectedTower
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.cell_tower, size: 18),
                        label: Text(tr('حدد البرج المتصل', 'Locate connected cell')),
                      ),
                      OutlinedButton.icon(
                        onPressed: _showBandLockInfo,
                        icon: const Icon(Icons.lock_outline, size: 18),
                        label: Text(tr('قفل النطاقات', 'Band lock')),
                      ),
                      TextButton.icon(
                        onPressed: _changeCellDatabaseApiKey,
                        icon: const Icon(Icons.key, size: 17),
                        label: Text(tr('تغيير مفتاح البرج', 'Change tower key')),
                      ),
                    ],
                  ),
                  if (connectedTowerPosition != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: subPanelColor,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        tr(
                          'آخر تحقق · الخلية: ' + (connectedTowerVerifiedSnapshot?['cellId']?.toString() ?? '—') + ' · النطاق المؤكد: ' + (connectedTowerVerifiedSnapshot?['band']?.toString() ?? '—') + '\nالمسافة التقريبية: ' + (towerDistanceForFrame == null ? tr('GPS غير حديث', 'GPS not current') : _formatTowerDistance(towerDistanceForFrame)) + ' · هامش تقدير الموقع: ' + (connectedTowerRangeMeters?.toString() ?? '—') + ' م · عينات القاعدة: ' + (connectedTowerSamples?.toString() ?? '—'),
                          'Last verification · Cell: ' + (connectedTowerVerifiedSnapshot?['cellId']?.toString() ?? '—') + ' · Verified band: ' + (connectedTowerVerifiedSnapshot?['band']?.toString() ?? '—') + '\nEstimated distance: ' + (towerDistanceForFrame == null ? tr('GPS غير حديث', 'GPS not current') : _formatTowerDistance(towerDistanceForFrame)) + ' · Location estimate margin: ' + (connectedTowerRangeMeters?.toString() ?? '—') + ' m · Samples: ' + (connectedTowerSamples?.toString() ?? '—'),
                        ),
                        style: TextStyle(color: primaryTextColor, fontSize: 11, height: 1.4),
                      ),
                    ),
                  if (connectedTowerPosition != null && _ordinaryTowerScopeUnconfirmed)
                    Text(tr('آخر موقع مؤكد؛ القراءة الحالية لا تحدد شريحة البيانات. أعد تحديد البرج للتحقق.',
                      'Last verified location; current reading cannot identify the data SIM. Locate the cell again to verify.')),
                  if (towerLookupStatus.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        towerLookupStatus,
                        style: TextStyle(color: mutedTextColor, fontSize: 10, height: 1.35),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  Text(
                    tr(
                      'الألوان: أخضر قوي • أصفر متوسط • أحمر ضعيف. يحتاج المسار إلى قراءات محفوظة مع GPS.',
                      'Colors: green strong • yellow fair • red weak. The route needs saved GPS measurements.',
                    ),
                    style: TextStyle(color: mutedTextColor, fontSize: 10),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 18,
          right: 16,
          child: FloatingActionButton(
            heroTag: 'map_current_location',
            onPressed: _locatingMapGps ? null : _locateCurrentMapPosition,
            child: const Icon(Icons.my_location),
          ),
        ),
      ],
    );
  }

  Widget _historyStatistic(String label, String value) => Container(
    padding: const EdgeInsets.all(11),
    decoration: BoxDecoration(
      color: subPanelColor,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: accentColor.withValues(alpha: 0.16)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: mutedTextColor, fontSize: 11)),
        const SizedBox(height: 5),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: primaryTextColor, fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ],
    ),
  );

  Widget _historyAnalyticsCard() {
    final visible = SignalHistoryAnalytics.filterByWindow(
      records: readingHistory,
      window: selectedHistoryWindow,
    );
    final summary = SignalHistoryAnalytics.summarize(visible);
    final tiles = <Widget>[
      _historyStatistic(tr('عدد القراءات', 'Readings'), summary.readingCount.toString()),
      _historyStatistic(
        tr('متوسط RSRP · ${summary.rsrpSampleCount} عينة', 'Average RSRP · ${summary.rsrpSampleCount} samples'),
        summary.averageRsrp == null ? '—' : '${summary.averageRsrp!.toStringAsFixed(1)} dBm',
      ),
      _historyStatistic(
        tr('أضعف RSRP', 'Weakest RSRP'),
        summary.weakestRsrp == null ? '—' : '${summary.weakestRsrp} dBm',
      ),
      _historyStatistic(
        tr('أقوى RSRP', 'Strongest RSRP'),
        summary.strongestRsrp == null ? '—' : '${summary.strongestRsrp} dBm',
      ),
      _historyStatistic(
        tr('متوسط SINR · ${summary.sinrSampleCount} عينة', 'Average SINR · ${summary.sinrSampleCount} samples'),
        summary.averageSinr == null ? '—' : '${summary.averageSinr!.toStringAsFixed(1)} dB',
      ),
      _historyStatistic(tr('الخلايا المختلفة', 'Distinct cells'), summary.distinctCellCount.toString()),
    ];

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.analytics_outlined, color: accentColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr('تحليل سجل القياسات', 'Measurement analytics'),
                    style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 4,
              children: [
                ChoiceChip(
                  label: Text(tr('15 دقيقة', '15 min')),
                  selected: selectedHistoryWindow == SignalHistoryWindow.minutes15,
                  onSelected: (selected) {
                    if (selected) setState(() => selectedHistoryWindow = SignalHistoryWindow.minutes15);
                  },
                ),
                ChoiceChip(
                  label: Text(tr('ساعة', '1 hour')),
                  selected: selectedHistoryWindow == SignalHistoryWindow.hour1,
                  onSelected: (selected) {
                    if (selected) setState(() => selectedHistoryWindow = SignalHistoryWindow.hour1);
                  },
                ),
                ChoiceChip(
                  label: Text(tr('كل السجل', 'All history')),
                  selected: selectedHistoryWindow == SignalHistoryWindow.all,
                  onSelected: (selected) {
                    if (selected) setState(() => selectedHistoryWindow = SignalHistoryWindow.all);
                  },
                ),
              ],
            ),
            const SizedBox(height: 7),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 520 ? 3 : 2;
                final tileWidth = (constraints.maxWidth - (columns - 1) * 8) / columns;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: tiles.map((tile) => SizedBox(width: tileWidth, child: tile)).toList(),
                );
              },
            ),
            const SizedBox(height: 7),
            Text(
              tr(
                'المتوسطات تُحسب من القراءات المتاحة فقط؛ لا يتم تخمين القيم الناقصة.',
                'Averages use only available readings; missing values are never estimated.',
              ),
              style: TextStyle(color: mutedTextColor, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildHistoryTab() {
    final visibleHistory = SignalHistoryAnalytics.filterByWindow(
      records: readingHistory,
      window: selectedHistoryWindow,
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('سجل القياسات', 'Measurement history'),
                        style: TextStyle(color: primaryTextColor, fontSize: 20, fontWeight: FontWeight.w900)),
                    Text(tr('آخر 200 قراءة محفوظة على الجهاز', 'Last 200 readings stored on this device'),
                        style: TextStyle(color: mutedTextColor, fontSize: 11)),
                  ],
                ),
              ),
              IconButton.filledTonal(
                tooltip: tr('نسخ بصيغة CSV', 'Copy CSV'),
                onPressed: readingHistory.isEmpty ? null : copyHistoryCsv,
                icon: const Icon(Icons.copy),
              ),
              IconButton.filledTonal(
                tooltip: tr('تصدير ملف CSV', 'Export CSV file'),
                onPressed: readingHistory.isEmpty ? null : shareHistoryCsvFile,
                icon: const Icon(Icons.table_view_outlined),
              ),
              IconButton.filledTonal(
                tooltip: tr('تصدير إلى Google Earth (KML)', 'Export to Google Earth (KML)'),
                onPressed: readingHistory.isEmpty ? null : shareHistoryKml,
                icon: const Icon(Icons.public),
              ),
              IconButton.filledTonal(
                tooltip: tr('مسح السجل', 'Clear history'),
                onPressed: readingHistory.isEmpty ? null : clearReadingHistory,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ),
        _historyAnalyticsCard(),
        Expanded(
          child: readingHistory.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.history, size: 24, color: mutedTextColor),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            tr('لا توجد قياسات محفوظة بعد. اقرأ الإشارة لبدء السجل.', 'No measurements saved yet. Read the signal to start the history.'),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: mutedTextColor),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : visibleHistory.isEmpty
                  ? Center(
                      child: Text(
                        tr('لا توجد قراءات ضمن هذه الفترة.', 'No readings in this time range.'),
                        style: TextStyle(color: mutedTextColor),
                      ),
                    )
                  : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 18),
                  itemCount: visibleHistory.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 7),
                  itemBuilder: (context, index) {
                    final item = visibleHistory[index];
                    final radio = item['radioTech']?.toString() ?? item['network']?.toString() ?? '—';
                    final cell = item['cellId']?.toString() ?? '—';
                    final pci = item['pci']?.toString() ?? '—';
                    final rsrp = item['rsrp']?.toString() ?? '—';
                    final sinr = item['sinr']?.toString() ?? '—';
                    final hasGps = item['latitude'] is num && item['longitude'] is num;
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: accentColor.withValues(alpha: 0.14),
                          child: Icon(Icons.cell_tower, color: accentColor),
                        ),
                        title: Text('${item['carrier'] ?? '—'}  •  $radio',
                            style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          '${_formatReadingTime(item['time'])}\nCell: $cell  •  PCI: $pci\nBand: ${item['band'] ?? '—'}  •  RSSI: ${item['rssi'] ?? '—'} dBm\nRSRP: $rsrp dBm  •  SINR: $sinr dB',
                          style: TextStyle(color: mutedTextColor, fontSize: 12, height: 1.45),
                        ),
                        isThreeLine: true,
                        trailing: hasGps
                            ? IconButton(
                                tooltip: tr('عرض على الخريطة', 'Show on map'),
                                icon: Icon(Icons.location_on, color: accentColor),
                                onPressed: () {
                                  final point = LatLng(
                                    (item['latitude'] as num).toDouble(),
                                    (item['longitude'] as num).toDouble(),
                                  );
                                  setState(() {
                                    currentPosition = point;
                                    selectedTab = 1;
                                  });
                                  WidgetsBinding.instance.addPostFrameCallback((_) {
                                    if (mounted) mapController.move(point, 15);
                                  });
                                },
                              )
                            : null,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  String _csvValue(dynamic value) {
    final text = value?.toString() ?? '';
    return '"${text.replaceAll('"', '""')}"';
  }

  String _xmlEscape(dynamic value) {
    return (value?.toString() ?? '')
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  String _kmlSignalStyle(dynamic value) {
    final rsrp = (value as num?)?.toInt();
    if (rsrp == null) return 'signalUnknown';
    if (rsrp >= -90) return 'signalStrong';
    if (rsrp >= -100) return 'signalGood';
    if (rsrp >= -110) return 'signalFair';
    return 'signalWeak';
  }

  String buildKmlDocument() {
    final records = readingHistory.where((item) =>
      item['latitude'] is num && item['longitude'] is num
    ).toList();
    final output = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln('<kml xmlns="http://www.opengis.net/kml/2.2">')
      ..writeln('<Document>')
      ..writeln('<name>IRAQ NETWORK MONITOR</name>')
      ..writeln('<description>Mobile network signal measurements with GPS coordinates</description>');

    const styles = <String, String>{
      'signalStrong': 'ff16a34a',
      'signalGood': 'ff84cc16',
      'signalFair': 'ff0b9ff5',
      'signalWeak': 'ff2626dc',
      'signalUnknown': 'ff808080',
    };
    for (final entry in styles.entries) {
      output
        ..writeln('<Style id="${entry.key}">')
        ..writeln('<IconStyle><color>${entry.value}</color><scale>0.85</scale>')
        ..writeln('<Icon><href>http://maps.google.com/mapfiles/kml/shapes/placemark_circle.png</href></Icon>')
        ..writeln('</IconStyle></Style>');
    }

    for (final item in records) {
      final latitude = (item['latitude'] as num).toDouble();
      final longitude = (item['longitude'] as num).toDouble();
      final radio = item['radioTech'] ?? item['network'] ?? '—';
      final timestamp = _formatReadingTime(item['time']);
      final name = '${item['carrier'] ?? 'Network'} - $timestamp';
      final description = [
        'Network: $radio',
        'Cell ID: ${item['cellId'] ?? '—'}',
        'eNB ID: ${item['enbId'] ?? '—'}',
        'PCI: ${item['pci'] ?? '—'}',
        'TAC: ${item['tac'] ?? '—'}',
        'Band: ${item['band'] ?? '—'}',
        'RSSI: ${item['rssi'] ?? '—'} dBm',
        'RSRP: ${item['rsrp'] ?? '—'} dBm',
        'RSRQ: ${item['rsrq'] ?? '—'} dB',
        'SINR: ${item['sinr'] ?? '—'} dB',
        'Channel: ${item['channel'] ?? item['earfcn'] ?? item['arfcn'] ?? '—'}',
        'Time: ${item['time'] ?? '—'}',
      ].join('\n');

      output
        ..writeln('<Placemark>')
        ..writeln('<name>${_xmlEscape(name)}</name>')
        ..writeln('<description>${_xmlEscape(description)}</description>')
        ..writeln('<styleUrl>#${_kmlSignalStyle(item['rsrp'])}</styleUrl>')
        ..writeln('<Point><coordinates>$longitude,$latitude,0</coordinates></Point>')
        ..writeln('</Placemark>');
    }

    output
      ..writeln('</Document>')
      ..writeln('</kml>');
    return output.toString();
  }

  Future<void> shareHistoryKml() async {
    final count = readingHistory.where((item) =>
      item['latitude'] is num && item['longitude'] is num
    ).length;
    if (count == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr(
          'لا توجد قياسات مرتبطة بإحداثيات GPS لتصديرها.',
          'There are no GPS-linked measurements to export.',
        ))),
      );
      return;
    }
    try {
      final result = await platform.invokeMethod<String>(
        'shareKml',
        {'content': buildKmlDocument()},
      );
      if (mounted && result == 'share_opened') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(
            'تم تجهيز ملف KML؛ اختر Google Earth أو التطبيق المناسب.',
            'KML export is ready; choose Google Earth or another app.',
          ))),
        );
      }
    } on PlatformException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(
            'تعذر تصدير KML: ${error.message ?? error.code}',
            'KML export failed: ${error.message ?? error.code}',
          ))),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('تعذر إنشاء ملف KML: $error', 'Could not create KML: $error'))),
        );
      }
    }
  }

  String buildHistoryCsv() {
    const columns = <String>[
      'time', 'carrier', 'network', 'radioTech', 'cellId', 'enbId', 'pci',
      'tac', 'band', 'rssi', 'earfcn', 'arfcn', 'rsrp', 'rsrq', 'sinr',
      'latitude', 'longitude'
    ];
    final rows = <String>[
      columns.join(','),
      ...readingHistory.map((item) => columns.map((key) => _csvValue(item[key])).join(',')),
    ];
    return rows.join('\r\n');
  }

  Future<void> copyHistoryCsv() async {
    await Clipboard.setData(ClipboardData(text: buildHistoryCsv()));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('تم نسخ سجل القياسات بصيغة CSV', 'Measurement history copied as CSV'))),
      );
    }
  }

  Future<void> shareHistoryCsvFile() async {
    if (readingHistory.isEmpty) return;
    try {
      final result = await platform.invokeMethod<String>(
        'shareCsv',
        {'content': buildHistoryCsv()},
      );
      if (mounted && result == 'share_opened') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(
            'تم تجهيز ملف CSV. اختر Excel أو التطبيق المناسب لحفظه.',
            'CSV file is ready. Choose Excel or another app to save it.',
          ))),
        );
      }
    } on PlatformException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(
            'تعذر تصدير ملف CSV: ${error.message ?? error.code}',
            'CSV export failed: ${error.message ?? error.code}',
          ))),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(
            'تعذر إنشاء ملف CSV: $error',
            'Could not create CSV file: $error',
          ))),
        );
      }
    }
  }

  Future<void> clearReadingHistory() async {
    final file = await _historyFile();
    readingHistory.clear();
    signalHistory.clear();
    sinrHistory.clear();
    if (await file.exists()) await file.delete();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final destinations = <NavigationDestination>[
      NavigationDestination(icon: const Icon(Icons.network_cell), selectedIcon: const Icon(Icons.network_cell), label: tr('الشبكة', 'Network')),
      NavigationDestination(icon: const Icon(Icons.map_outlined), selectedIcon: const Icon(Icons.map), label: tr('الخريطة', 'Map')),
      NavigationDestination(icon: const Icon(Icons.history), selectedIcon: const Icon(Icons.history), label: tr('السجل', 'History')),
      NavigationDestination(icon: const Icon(Icons.build_outlined), selectedIcon: const Icon(Icons.build), label: tr('الأدوات', 'Tools')),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cell_tower, color: accentColor, size: 23),
            const SizedBox(width: 9),
            const Flexible(child: Text('IRAQ NETWORK MONITOR', overflow: TextOverflow.ellipsis)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: tr('الإعدادات', 'Settings'),
            onPressed: showSettings,
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.settings_outlined),
                if (pendingVersion != null)
                  const Positioned(
                    top: -2,
                    right: -2,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle),
                      child: SizedBox(width: 9, height: 9),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: selectedTab,
        children: [buildNetworkTab(), buildMapTab(), buildHistoryTab(), buildToolsTab()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedTab,
        onDestinationSelected: (index) => setState(() => selectedTab = index),
        destinations: destinations,
      ),
    );
  }
}

class SignalHistoryPainter extends CustomPainter {
  SignalHistoryPainter(this.values, {this.sinrValues = const <double>[]});

  final List<int> values;
  final List<double> sinrValues;

  void _drawSeries(
    Canvas canvas,
    Size size,
    List<num> samples,
    double minValue,
    double maxValue,
    Color color,
  ) {
    if (samples.length < 2) return;
    final path = ui.Path();
    for (var i = 0; i < samples.length; i++) {
      final x = size.width * i / (samples.length - 1);
      final normalized = ((samples[i].toDouble() - minValue) /
              (maxValue - minValue))
          .clamp(0.0, 1.0).toDouble();
      final y = size.height - normalized * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = Colors.grey.withValues(alpha: 0.25)
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    // Separate fixed ranges keep the two engineering metrics readable.
    _drawSeries(canvas, size, values, -140, -40, const Color(0xFF16A34A));
    _drawSeries(canvas, size, sinrValues, -20, 40, const Color(0xFFF59E0B));
  }

  @override
  bool shouldRepaint(covariant SignalHistoryPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.sinrValues != sinrValues;
}
