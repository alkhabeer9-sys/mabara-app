import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:local_auth/local_auth.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:webview_flutter/webview_flutter.dart';

// غيّر هذا لرابط موقعك (بدون / بالأخير)
const String kBaseUrl = 'https://mabarah.freedev.app';

/// رقم نسخة هذا البناء — ارفعه مع كل Release (يجب أن يطابق versionCode).
const int kAppVersionCode = 2;

class Api {
  static String? token;
  // هل العضو إداري؟ (الإداري لا يرى "محادثة الإدارة" — يرد من الموقع)
  static bool isAdmin = false;
  // كوكي تجاوز حماية الاستضافة المجانية (aes.js) — يُجلب عبر WebView مرة واحدة
  static String? cookies;

  static const _browserUA =
      'Mozilla/5.0 (Linux; Android 16; SM-S928B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/153.0.0.0 Mobile Safari/537.36';

  static Map<String, String> get headers => {
        'Content-Type': 'application/json',
        'User-Agent': _browserUA,
        if (token != null) 'Authorization': 'Bearer $token',
        if (cookies != null && cookies!.isNotEmpty) 'Cookie': cookies!,
      };

  static Map<String, String> get plainHeaders => {
        'Content-Type': 'application/json',
        'User-Agent': _browserUA,
        if (cookies != null && cookies!.isNotEmpty) 'Cookie': cookies!,
      };

  // نرسل التوكن أيضاً ?token= لأن الاستضافات المجانية قد تحذف الهيدر،
  // وi=1 لمطابقة سلوك المتصفح بعد اجتياز التحقق (يمنع إعادة التحدي)
  static String u(String path) =>
      '$kBaseUrl$path${token != null ? '?token=${Uri.encodeComponent(token!)}&i=1' : ''}';

  /// صفحة حماية البوت (aes.js) بدل JSON؟
  static bool isChallenge(String body) =>
      body.contains('aes.js') || body.contains('__test=');

  static Future<Map<String, dynamic>> login(int num, String pw) async {
    final r = await http.post(Uri.parse('$kBaseUrl/api/login.php'),
        headers: plainHeaders,
        body: jsonEncode({'member_number': num, 'password': pw}));
    if (isChallenge(r.body)) {
      throw const FormatException('CHALLENGE_AES');
    }
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    if (j['ok'] == true) {
      // جلسة مؤقتة فقط: التوكن في الذاكرة ولا يُحفظ — إغلاق التطبيق = خروج
      token = j['token'] as String?;
      final m = j['member'];
      if (m is Map && m['is_admin'] == true) isAdmin = true;
    }
    return j;
  }

  static Future<Map<String, dynamic>> balance() async {
    final r =
        await http.get(Uri.parse(u('/api/balance.php')), headers: headers);
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> applyLoan(
      {required double amount,
      required int count,
      String? guarantor,
      String purpose = ''}) async {
    final payload = {
      'token': token,
      'amount_num': amount,
      'install_count': count,
      if (guarantor != null && guarantor.isNotEmpty) 'g_member_number': guarantor,
      'g_relation': 'قريب',
      if (purpose.isNotEmpty) 'loan_purpose': purpose,
    };
    try {
      final r = await http.post(Uri.parse(u('/api/loan_apply.php')),
          headers: headers, body: jsonEncode(payload));
      if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
      return jsonDecode(r.body) as Map<String, dynamic>;
    } on FormatException {
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> myLoans() async {
    final r =
        await http.get(Uri.parse(u('/api/my_loans.php')), headers: headers);
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> subscriptions() async {
    final r = await http.get(Uri.parse(u('/api/subscriptions.php')),
        headers: headers);
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> announcements() async {
    final r = await http.get(Uri.parse(u('/api/announcements.php')),
        headers: headers);
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> events() async {
    final r = await http.get(Uri.parse(u('/api/events.php')),
        headers: headers);
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> clearance() async {
    final r = await http.get(Uri.parse(u('/api/clearance.php')),
        headers: headers);
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> changePassword(
      String cur, String p1, String p2) async {
    final payload = {
      'token': token,
      'current_password': cur,
      'new_password': p1,
      'new_password2': p2,
    };
    final r = await http.post(Uri.parse(u('/api/change_password.php')),
        headers: headers, body: jsonEncode(payload));
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> chatHistory({int after = 0}) async {
    final r = await http.get(
        Uri.parse(u('/api/msg_history.php${after > 0 ? '&after=$after' : ''}')),
        headers: headers);
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> chatClear() async {
    final payload = {'token': token, 'confirm': 'yes'};
    final r = await http.post(Uri.parse(u('/api/msg_clear.php')),
        headers: headers, body: jsonEncode(payload));
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> chatSend(String text) async {
    final payload = {'token': token, 'message': text};
    final r = await http.post(Uri.parse(u('/api/msg_send.php')),
        headers: headers, body: jsonEncode(payload));
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> payNotice(
      {required String kind,
      required double amount,
      String month = '',
      String loanId = '',
      String method = '',
      String ref = ''}) async {
    final r = await http.post(Uri.parse(u('/api/pay_notice.php')),
        headers: headers,
        body: jsonEncode({
          'token': token,
          'kind': kind,
          'amount': amount,
          'month': month,
          'loan_id': loanId,
          'method': method,
          'ref': ref,
        }));
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> myNotices() async {
    final r = await http.get(Uri.parse(u('/api/my_notices.php')),
        headers: headers);
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> payNotices() async {
    final r = await http.get(Uri.parse(u('/api/pay_notices.php')),
        headers: headers);
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> payDecide(
      int noticeId, String decision) async {
    final r = await http.post(Uri.parse(u('/api/pay_decide.php')),
        headers: headers,
        body: jsonEncode(
            {'token': token, 'notice_id': noticeId, 'decision': decision}));
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> subAdd(
      int memberNumber, String month, double amount) async {
    final r = await http.post(Uri.parse(u('/api/sub_add.php')),
        headers: headers,
        body: jsonEncode({
          'token': token,
          'member_number': memberNumber,
          'month': month,
          'amount': amount
        }));
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> myGuarantees() async {
    final r = await http.get(Uri.parse(u('/api/my_guarantees.php')),
        headers: headers);
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> guaranteeRespond(
      String loanId, String decision) async {
    final payload = {
      'token': token,
      'loan_id': loanId,
      'decision': decision,
    };
    final r = await http.post(Uri.parse(u('/api/guarantee_respond.php')),
        headers: headers, body: jsonEncode(payload));
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> guarantorCheck(String gNum) async {
    final r = await http.post(Uri.parse(u('/api/guarantor_check.php')),
        headers: headers,
        body: jsonEncode({'token': token, 'g_member_number': gNum}));
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> adminOverview() async {
    final r = await http.get(Uri.parse(u('/api/admin_overview.php')),
        headers: headers);
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> loanVote(
      String loanId, String decision, String note) async {
    final r = await http.post(Uri.parse(u('/api/loan_vote.php')),
        headers: headers,
        body: jsonEncode(
            {'token': token, 'loan_id': loanId, 'decision': decision, 'note': note}));
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>?> appVersion() async {
    // علني وصامت: أي فشل يعني لا تحديث
    try {
      final r = await http.get(Uri.parse('$kBaseUrl/api/app_version.php'));
      if (isChallenge(r.body)) return null;
      final j = jsonDecode(r.body);
      return j is Map<String, dynamic> ? j : null;
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> appVersionSave(
      int code, String name, String url, String notes) async {
    final r = await http.post(Uri.parse(u('/api/app_version_save.php')),
        headers: headers,
        body: jsonEncode({
          'token': token,
          'code': code,
          'name': name,
          'url': url,
          'notes': notes
        }));
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> myHelp() async {
    final r =
        await http.get(Uri.parse(u('/api/my_help.php')), headers: headers);
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> helpApply(
      String subject, String message) async {
    final payload = {
      'token': token,
      'subject': subject,
      'message': message,
    };
    final r = await http.post(Uri.parse(u('/api/help_apply.php')),
        headers: headers, body: jsonEncode(payload));
    if (isChallenge(r.body)) throw const FormatException('CHALLENGE_AES');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  static Future<void> logout() async {
    token = null;
    isAdmin = false;
    // ملاحظة: كوكي الحماية يبقى محفوظاً (غير حساس) لتسريع الدخول القادم
  }
}

/// متصفح دافئ دائم (مخفي) يحمل سياق الكوكيز الصالح — الطلبات عبره
/// صامتة وفورية متى نجحت، وتُغني عن شاشة التحميل في معظم الحالات.
class WarmBrowser {
  static WebViewController? _ctrl;
  static void attach(WebViewController c) => _ctrl = c;

  static Future<String> call(String path,
      {String method = 'GET',
      Map<String, dynamic> body = const {}}) async {
    final ctrl = _ctrl;
    if (ctrl == null) throw const FormatException('WARM_NOT_READY');
    final bodyLit = jsonEncode(jsonEncode(body));
    await ctrl.runJavaScript(
        "window.__apiResult='PENDING'; fetch(${jsonEncode(path)}, {method:${jsonEncode(method)}, headers:${jsonEncode(Api.headers)}${method == 'GET' ? '' : ', body:$bodyLit'}}).then(function(r){return r.text();}).then(function(t){window.__apiResult=t;}).catch(function(e){window.__apiResult='JSERR:'+e;});");
    for (var i = 0; i < 40; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
      try {
        final res =
            await ctrl.runJavaScriptReturningResult('window.__apiResult');
        var txt = res.toString();
        try {
          final un = jsonDecode(txt);
          if (un is String) txt = un;
        } catch (_) {}
        if (txt != 'null' && txt != 'PENDING' && txt.isNotEmpty) {
          if (txt.startsWith('JSERR:')) throw FormatException(txt);
          return txt;
        }
      } on FormatException {
        rethrow;
      } catch (_) {}
    }
    throw const FormatException('WARM_TIMEOUT');
  }
}

class HiddenBrowser extends StatefulWidget {
  const HiddenBrowser({super.key});
  @override
  State<HiddenBrowser> createState() => _HiddenBrowserState();
}

class _HiddenBrowserState extends State<HiddenBrowser> {
  late final WebViewController ctrl;
  @override
  void initState() {
    super.initState();
    ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..loadRequest(Uri.parse('$kBaseUrl/api/login.php'));
    WarmBrowser.attach(ctrl);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
        width: 1, height: 1, child: WebViewWidget(controller: ctrl));
  }
}

/// نص طلب عبر (المتصفح الدافئ الصامت أولاً، ثم شاشة التحميل المرئية).
Future<String?> _loaderText(BuildContext context, String method,
    String path, Map<String, dynamic> body) async {
  try {
    final t = await WarmBrowser.call(path, method: method, body: body)
        .timeout(const Duration(seconds: 8));
    if (!Api.isChallenge(t)) return t;
  } catch (_) {}
  if (!context.mounted) return null;
  final raw = await Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => Directionality(
              textDirection: TextDirection.rtl,
              child: ApiLoaderScreen(
                  method: method, path: path, body: body))));
  if (raw == null || (raw as String).isEmpty) return null;
  return raw as String;
}

/// جلب مع fallback تلقائي عند اعتراض الحماية (صامت ثم مرئي).
Future<Map<String, dynamic>?> fetchWithFallback(
    BuildContext context,
    Future<Map<String, dynamic>> Function() direct,
    String method,
    String path, [
    Map<String, dynamic> body = const {},
  ]) async {
  try {
    return await direct();
  } on FormatException catch (e) {
    if (!e.message.contains('CHALLENGE_AES') || !context.mounted) return null;
    final txt = await _loaderText(context, method, path, body);
    if (txt == null) return null;
    try {
      return jsonDecode(txt) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }
}

/// تذكير محلي داخل التلفون (بدون سيرفر): تنبيه شهري يوم 1 الساعة 9 صباحاً
/// بتوقيت البحرين ما دام عليك قرض قائم.
class Notif {
  static final FlutterLocalNotificationsPlugin _plg =
      FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Bahrain'));
      const and = AndroidInitializationSettings('@mipmap/ic_launcher');
      await _plg.initialize(const InitializationSettings(android: and));
      final andPlg = _plg.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await andPlg?.requestNotificationsPermission();
      await andPlg?.requestExactAlarmsPermission();
      _ready = true;
    } catch (_) {}
  }

  /// إشعار فوري (رد إداري جديد أثناء فتح الدردشة).
  static Future<void> instant(String title, String body) async {
    if (!_ready) return;
    try {
      const det = NotificationDetails(
          android: AndroidNotificationDetails('mabara_chat', 'رسائل الإدارة',
              importance: Importance.high, priority: Priority.high));
      await _plg.show(
          DateTime.now().millisecondsSinceEpoch ~/ 1000, title, body, det);
    } catch (_) {}
  }

  /// إلغاء التذكير الشهري (عند إيقافه من الإعدادات).
  static Future<void> cancelMonthly() async {
    if (!_ready) return;
    try {
      await _plg.cancel(77);
    } catch (_) {}
  }

  static Future<void> syncMonthly(bool hasLoan) async {
    if (!_ready) return;
    try {
      await _plg.cancel(77);
      if (!hasLoan) return;
      final now = tz.TZDateTime.now(tz.local);
      var first = tz.TZDateTime(
          tz.local, now.year, now.month, 1, 9);
      if (!first.isAfter(now)) {
        first = tz.TZDateTime(
            tz.local, now.month == 12 ? now.year + 1 : now.year,
            now.month == 12 ? 1 : now.month + 1, 1, 9);
      }
      const det = NotificationDetails(
          android: AndroidNotificationDetails(
              'mabara_dues', 'تذكيرات الأقساط',
              channelDescription: 'تنبيه شهري بسداد القسط',
              importance: Importance.high,
              priority: Priority.high));
      await _plg.zonedSchedule(77, 'مبرة آل كاظم',
          'تذكير: قسطك الشهري مستحق — سدد قبل التأخر.', first, det,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime);
    } catch (_) {}
  }
}

/// دخول بالبصمة: تُحفظ العضوية وكلمة المرور مشفّرة في التلفون فقط،
/// ولا تغادر الجهاز أبداً — تُرسل للموقع فقط لحظة الدخول.
class Bio {
  static const _store = FlutterSecureStorage();

  static Future<bool> get hasSaved async =>
      await _store.containsKey(key: 'bio_num');

  static Future<void> save(int num, String pw) async {
    await _store.write(key: 'bio_num', value: '$num');
    await _store.write(key: 'bio_pw', value: pw);
  }

  static Future<List<String>?> read() async {
    final n = await _store.read(key: 'bio_num');
    final p = await _store.read(key: 'bio_pw');
    if (n == null || p == null) return null;
    return [n, p];
  }

  static Future<void> clear() async {
    await _store.delete(key: 'bio_num');
    await _store.delete(key: 'bio_pw');
  }

  static Future<bool> authenticate() async {
    try {
      final auth = LocalAuthentication();
      if (!await auth.canCheckBiometrics || !await auth.isDeviceSupported()) {
        return false;
      }
      return await auth.authenticate(
          localizedReason: 'سجّل الدخول بالبصمة لمبرة آل كاظم',
          options: const AuthenticationOptions(
              biometricOnly: true, stickyAuth: true));
    } catch (_) {
      return false;
    }
  }
}

/// وضع السمة العام: فاتح/داكن (يُحفظ في الإعدادات).
final ValueNotifier<ThemeMode> appThemeMode =
    ValueNotifier(ThemeMode.light);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Notif.init();
  final p = await SharedPreferences.getInstance();
  // لا استعادة لجلسة سابقة عمداً: كل فتح للتطبيق يتطلب دخولاً (أمان)
  final c = p.getString('cookies');
  if (c != null && c.isNotEmpty) Api.cookies = c;
  if ((p.getString('theme') ?? 'light') == 'dark') {
    appThemeMode.value = ThemeMode.dark;
  }
  runApp(const MabaraApp());
}

class MabaraApp extends StatelessWidget {
  const MabaraApp({super.key});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
        valueListenable: appThemeMode,
        builder: (_, mode, __) => MaterialApp(
              title: 'مبرة آل كاظم',
              locale: const Locale('ar'),
              debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        textTheme: GoogleFonts.cairoTextTheme(),
        // الهوية البصرية 2026 — ألوان شعار المبرة: أخضر #103A26 وذهبي #BC8F30
        colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF103A26),
            primary: const Color(0xFF1C5239),
            secondary: const Color(0xFFBC8F30),
            brightness: Brightness.light),
        scaffoldBackgroundColor: const Color(0xFFF7F5EE),
        appBarTheme: const AppBarTheme(centerTitle: true, elevation: 0),
        cardTheme: CardThemeData(
            elevation: 2,
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20))),
        inputDecorationTheme: InputDecorationTheme(
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
        filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)))),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        textTheme: GoogleFonts.cairoTextTheme(
            ThemeData(brightness: Brightness.dark).textTheme),
        colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF103A26),
            secondary: const Color(0xFFD9B45E),
            brightness: Brightness.dark),
        scaffoldBackgroundColor: const Color(0xFF0E1712),
        appBarTheme: const AppBarTheme(centerTitle: true, elevation: 0),
        cardTheme: CardThemeData(
            elevation: 2,
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20))),
        inputDecorationTheme: InputDecorationTheme(
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
        filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)))),
      ),
      themeMode: mode,
              home: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Api.token != null
                      ? const HomeScreen()
                      : const LoginScreen()),
            ));
  }
}

/// شاشة تحميل مرئية قصيرة: تنفّذ طلب API عبر fetch داخل WebView مرئي
/// (يثبت بالتجربة أنه يعمل، بخلاف المتصفح الخفي الذي يخنقه النظام).
/// تُستخدم عند اعتراض الحماية للطلب المباشر فقط.
class ApiLoaderScreen extends StatefulWidget {
  final String method;
  final String path;
  final Map<String, dynamic> body;
  const ApiLoaderScreen(
      {super.key,
      required this.method,
      required this.path,
      this.body = const {}});
  @override
  State<ApiLoaderScreen> createState() => _ApiLoaderScreenState();
}

class _ApiLoaderScreenState extends State<ApiLoaderScreen> {
  late final WebViewController ctrl;
  String status = 'جارٍ تحميل البيانات…';
  bool done = false;
  bool sent = false;

  Future<void> _runCall() async {
    if (sent) return;
    sent = true;
    try {
      final bodyLit = jsonEncode(jsonEncode(widget.body));
      await ctrl.runJavaScript(
          "window.__apiResult='PENDING'; fetch(${jsonEncode(widget.path)}, {method:${jsonEncode(widget.method)}, headers:${jsonEncode(Api.headers)}${widget.method == 'GET' ? '' : ', body:$bodyLit'}}).then(function(r){return r.text();}).then(function(t){window.__apiResult=t;}).catch(function(e){window.__apiResult='JSERR:'+e;});");
      for (var i = 0; i < 90; i++) {
        await Future.delayed(const Duration(seconds: 1));
        if (done || !mounted) return;
        try {
          final res =
              await ctrl.runJavaScriptReturningResult('window.__apiResult');
          var txt = res.toString();
          try {
            final un = jsonDecode(txt);
            if (un is String) txt = un;
          } catch (_) {}
          if (txt != 'null' && txt != 'PENDING' && txt.isNotEmpty) {
            done = true;
            if (mounted) Navigator.pop(context, txt);
            return;
          }
        } catch (_) {}
      }
      if (!done && mounted) {
        setState(() => status = 'طوّل التحميل — تحقق من الإنترنت ثم أعد المحاولة.');
      }
    } catch (e) {
      if (!done && mounted) Navigator.pop(context, 'JSERR:$e');
    }
  }

  @override
  void initState() {
    super.initState();
    ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(onPageFinished: (_) {
        _runCall();
      }))
      ..loadRequest(Uri.parse('$kBaseUrl/api/login.php'));
    Future.delayed(const Duration(seconds: 8), () => _runCall());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('جارٍ التحميل…')),
      body: Stack(children: [
        Opacity(opacity: 0.0, child: WebViewWidget(controller: ctrl)),
        Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 12),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(status, textAlign: TextAlign.center)),
          TextButton(
              onPressed: () => Navigator.pop(context, ''),
              child: const Text('إلغاء')),
        ])),
      ]),
    );
  }
}

/// شاشة تجاوز حماية الاستضافة المجانية: تفتح الموقع في WebView (يشغّل
/// جافاسكربت التحدي aes.js تلقائياً)، ثم تقرأ كوكي __test وتعيده للتطبيق.
class ChallengeScreen extends StatefulWidget {
  final int memberNumber;
  final String password;
  const ChallengeScreen(
      {super.key, required this.memberNumber, required this.password});
  @override
  State<ChallengeScreen> createState() => _ChallengeScreenState();
}

class _ChallengeScreenState extends State<ChallengeScreen> {
  late final WebViewController ctrl;
  String status = 'جارٍ التحقق الأمني من الموقع…';
  bool done = false;

  /// إتمام الدخول عبر fetch داخل المتصفح نفسه (كوكيز المتصفح تُرفق تلقائياً)
  /// ثم إعادة الكوكيز + نتيجة الدخول للتطبيق.
  Future<void> _finish(String header) async {
    if (done) return;
    done = true;
    String loginBody = '';
    try {
      if (mounted) {
        setState(() => status = 'تم العثور على الكوكي ✅ جارٍ تسجيل الدخول…');
      }
      final bodyLit = jsonEncode(jsonEncode({
        'member_number': widget.memberNumber,
        'password': widget.password,
      }));
      // نطلق fetch بدون انتظار مباشر (WebView لا ينتظر Promise) ثم نلتقط النتيجة بالpoll
      await ctrl.runJavaScript(
          "window.__loginResult=null; fetch('/api/login.php', {method:'POST', headers:{'Content-Type':'application/json'}, body: $bodyLit}).then(function(r){return r.text();}).then(function(t){window.__loginResult=t;}).catch(function(e){window.__loginResult='JSERR:'+e;});");
      for (var i = 0; i < 20; i++) {
        await Future.delayed(const Duration(seconds: 1));
        try {
          final res =
              await ctrl.runJavaScriptReturningResult('window.__loginResult');
          var txt = res.toString();
          try {
            final un = jsonDecode(txt);
            if (un is String) txt = un;
          } catch (_) {}
          if (txt != 'null' && txt.isNotEmpty) {
            debugPrint(
                'CHALLENGE_WEBLOGIN: ${txt.length > 300 ? txt.substring(0, 300) : txt}');
            loginBody = txt;
            break;
          }
        } catch (e) {
          debugPrint('CHALLENGE_WEBLOGIN_ERR: $e');
        }
      }
    } catch (e) {
      debugPrint('CHALLENGE_WEBLOGIN_ERR: $e');
    }
    if (mounted) {
      Navigator.pop(context, {'cookies': header, 'loginBody': loginBody});
    }
  }

  @override
  void initState() {
    super.initState();
    ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(onPageFinished: (url) async {
        if (done) return;
        debugPrint('CHALLENGE_PAGE: $url');
        setState(() => status = 'جارٍ التحقق… ($url)');
        // بعد اجتياز التحدي يضيف ?i=1 للرابط
        if (url.contains('?i=') || url.contains('&i=')) {
          try {
            final res = await ctrl.runJavaScriptReturningResult('document.cookie');
            var header = res.toString();
            debugPrint('CHALLENGE_COOKIE_RAW: $header');
            if (header.startsWith('"') && header.endsWith('"')) {
              header = header.substring(1, header.length - 1);
            }
            if (header.contains('__test=')) {
              await _finish(header);
            } else {
              setState(() => status = 'تم التحقق، جارٍ قراءة الكوكي…');
            }
          } catch (e) {
            debugPrint('CHALLENGE_COOKIE_ERR: $e');
          }
        }
      }))
      ..loadRequest(Uri.parse('$kBaseUrl/api/login.php'));
    // فاحص دوري: يلتقط الكوكي حتى لو لم يُطلق حدث تحميل صفحة
    Timer.periodic(const Duration(seconds: 3), (t) async {
      if (done) { t.cancel(); return; }
      if (!mounted) { t.cancel(); return; }
      try {
        final cur = await ctrl.currentUrl() ?? '';
        final res = await ctrl.runJavaScriptReturningResult('document.cookie');
        var header = res.toString();
        if (header.startsWith('"') && header.endsWith('"')) {
          header = header.substring(1, header.length - 1);
        }
        debugPrint('CHALLENGE_POLL: url=$cur cookie=${header.isEmpty ? "(empty)" : header}');
        if (mounted) {
          setState(() => status = header.contains('__test=')
              ? 'تم العثور على الكوكي ✅ جارٍ الدخول…'
              : 'يفحص… (${cur.length > 60 ? cur.substring(cur.length - 60) : cur}) | كوكي: ${header.isEmpty ? "فارغ" : "موجود بدون __test"}');
        }
        if (header.contains('__test=')) {
          t.cancel();
          await _finish(header);
        }
      } catch (_) {}
      // أوقف الفحص بعد ~3 دقائق
      if (!mounted) t.cancel();
    });
    // مهلة أمان: بعد 90 ثانية اعرض زر إعادة بدل الإغلاق التلقائي
    Future.delayed(const Duration(seconds: 90), () {
      if (!done && mounted) {
        setState(() => status = 'طوّل التحقق — اضغط تحديث أسفله.');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تحقق أمني — أول مرة فقط')),
      body: Column(children: [
        Padding(padding: const EdgeInsets.all(12), child: Text(status)),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          TextButton(
              onPressed: () => ctrl.reload(),
              child: const Text('🔄 تحديث التحقق')),
          TextButton(
              onPressed: () =>
                  Navigator.pop(context, {'cookies': '', 'loginBody': ''}),
              child: const Text('إلغاء')),
        ]),
        Expanded(child: WebViewWidget(controller: ctrl)),
      ]),
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final numC = TextEditingController();
  final pwC = TextEditingController();
  String msg = '';
  bool busy = false;
  bool hasBio = false;

  @override
  void initState() {
    super.initState();
    Bio.hasSaved.then((v) {
      if (mounted) setState(() => hasBio = v);
    });
    _checkUpdate();
  }

  /// فحص نسخة جديدة عند الفتح (صامت تماماً عند عدم وجود تحديث).
  Future<void> _checkUpdate() async {
    final v = await Api.appVersion();
    if (!mounted || v == null || v['ok'] != true) return;
    final code = (v['code'] as num?)?.toInt() ?? 0;
    final url = '${v['url'] ?? ''}';
    if (code <= kAppVersionCode || url.isEmpty) return;
    showDialog(
        context: context,
        builder: (d) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
                title: Text('تحديث جديد (${v['name'] ?? ''}) 🎉'),
                content: Text('${v['notes'] ?? 'تحسينات وإصلاحات.'}\n\nحمّل النسخة الجديدة وثبتها.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(d),
                      child: const Text('لاحقاً')),
                  FilledButton(
                      onPressed: () async {
                        Navigator.pop(d);
                        final uri = Uri.tryParse(url);
                        if (uri != null) {
                          await launchUrl(uri,
                              mode: LaunchMode.externalApplication);
                        }
                      },
                      child: const Text('تحميل التحديث')),
                ])));
  }

  /// دخول بالبصمة: تحقق محلي ثم دخول تلقائي بالبيانات المحفوظة.
  Future<void> goBio() async {
    setState(() {
      busy = true;
      msg = '';
    });
    final ok = await Bio.authenticate();
    if (!ok) {
      setState(() {
        msg = 'لم يتم التحقق بالبصمة.';
        busy = false;
      });
      return;
    }
    final creds = await Bio.read();
    if (creds == null) {
      setState(() {
        msg = 'لا توجد بصمة مسجلة — سجل الدخول بكلمة المرور أولاً.';
        busy = false;
        hasBio = false;
      });
      return;
    }
    numC.text = creds[0];
    pwC.text = creds[1];
    await go();
  }

  /// بعد نجاح الدخول بكلمة المرور: اعرض تفعيل البصمة مرة واحدة.
  Future<void> _offerBio(int num, String pw) async {
    if (!mounted || await Bio.hasSaved) return;
    final repo = await showDialog<bool>(
        context: context,
        builder: (d) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
                title: const Text('الدخول بالبصمة؟'),
                content: const Text(
                    'تفعيل الدخول ببصمة هذا التلفون بدل كلمة المرور؟ (تُحفظ مشفرة في جهازك فقط)'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(d, false),
                      child: const Text('لاحقاً')),
                  FilledButton(
                      onPressed: () => Navigator.pop(d, true),
                      child: const Text('تفعيل')),
                ])));
    if (repo == true) {
      if (await Bio.authenticate()) {
        await Bio.save(num, pw);
        if (mounted) setState(() => hasBio = true);
      }
    }
  }

  Future<void> go() async {
    setState(() { busy = true; msg = ''; });
    try {
      Map<String, dynamic> j;
      try {
        j = await Api.login(int.tryParse(numC.text.trim()) ?? 0, pwC.text);
      } on FormatException catch (e) {
        // حماية الاستضافة المجانية اعترضت الطلب المباشر
        if (!e.message.contains('CHALLENGE_AES')) rethrow;
        if (!mounted) return;
        final num = int.tryParse(numC.text.trim()) ?? 0;
        // 1) محاولة صامتة عبر المتصفح الدافئ (كوكيز الجلسات السابقة إن صلحت)
        Map<String, dynamic>? warmJ;
        try {
          final t = await WarmBrowser.call('$kBaseUrl/api/login.php',
                  method: 'POST',
                  body: {'member_number': num, 'password': pwC.text})
              .timeout(const Duration(seconds: 10));
          if (!Api.isChallenge(t)) {
            final dj = jsonDecode(t);
            if (dj is Map<String, dynamic>) warmJ = dj;
          }
        } catch (_) {}
        if (warmJ != null) {
          j = warmJ;
        } else {
          // 2) شاشة التحقق المرئية (حل تحدي جديد وحفظ كوكيزه)
          setState(() => msg = 'تحقق أمني أول مرة… أكمل خطوة المتصفح.');
        final raw = await Navigator.push(context, MaterialPageRoute(
            builder: (_) => Directionality(
                textDirection: TextDirection.rtl,
                child: ChallengeScreen(
                    memberNumber: num, password: pwC.text))));
        final ret = (raw as Map?) ?? {};
        final ckStr = (ret['cookies'] as String?) ?? '';
        final webBody = (ret['loginBody'] as String?) ?? '';
        if (ckStr.isEmpty) {
          setState(() => msg = 'تعذر اجتياز التحقق الأمني — حاول مجدداً.');
          setState(() => busy = false);
          return;
        }
        Api.cookies = ckStr;
        debugPrint('CHALLENGE_OK len=${Api.cookies!.length} hasTest=${Api.cookies!.contains('__test=')}');
        final p = await SharedPreferences.getInstance();
        await p.setString('cookies', Api.cookies!);
        // أولاً: نتيجة الدخول التي تمت داخل المتصفح نفسه
        Map<String, dynamic>? webJ;
        try {
          final decoded = jsonDecode(webBody);
          if (decoded is Map<String, dynamic>) webJ = decoded;
        } catch (_) {}
        if (webJ != null && webJ['ok'] == true) {
          j = webJ;
        } else {
          try {
            j = await Api.login(num, pwC.text);
          } catch (e) {
            debugPrint('API_LOGIN_RETRY_ERR: $e | webBody=${webBody.length > 200 ? webBody.substring(0, 200) : webBody}');
            final hasT = (Api.cookies ?? '').contains('__test=');
            setState(() => msg = 'فشل بعد التحقق (كوكي __test: ${hasT ? "موجود" : "مفقود"}): $e');
            setState(() => busy = false);
            return;
          }
        }
        }
      }
      if (j['ok'] == true) {
        // حفظ التوكن في الذاكرة فقط (الجلسة تنتهي بإغلاق التطبيق)
        if (Api.token == null && j['token'] is String) {
          Api.token = j['token'] as String;
        }
        final wm = j['member'];
        if (wm is Map && wm['is_admin'] == true) Api.isAdmin = true;
        await _offerBio(int.tryParse(numC.text.trim()) ?? 0, pwC.text);
        if (mounted) {
          Navigator.pushReplacement(context,
              MaterialPageRoute(builder: (_) => const Directionality(textDirection: TextDirection.rtl, child: HomeScreen())));
        }
      } else {
        setState(() => msg = (j['msg'] ?? 'تعذر الدخول').toString());
      }
    } catch (e) {
      debugPrint('API_LOGIN_ERR: $e | url=$kBaseUrl/api/login.php');
      setState(() => msg = 'تعذر الاتصال: $e');
    }
    setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [cs.primary, cs.primaryContainer])),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Card(
                elevation: 10,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(26)),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Image.asset('assets/logo-mark.png', height: 120,
                        errorBuilder: (_, __, ___) => Icon(
                            Icons.mosque,
                            size: 64,
                            color: cs.primary)),
                    const SizedBox(height: 8),
                    const Text('مبرة آل كاظم',
                        style: TextStyle(
                            fontSize: 22, fontWeight: FontWeight.bold)),
                    const Text('بوابة الأعضاء',
                        style:
                            TextStyle(color: Colors.grey, fontSize: 13)),
                    const SizedBox(height: 18),
          TextField(controller: numC, keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'رقم العضوية', border: OutlineInputBorder())),
          const SizedBox(height: 10),
          TextField(controller: pwC, obscureText: true,
              decoration: const InputDecoration(labelText: 'كلمة مرور الموقع', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity,
              child: FilledButton(onPressed: busy ? null : go,
                  child: Text(busy ? 'جارٍ الدخول…' : 'دخول'))),
          if (hasBio) ...[
            const SizedBox(height: 8),
            SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                    icon: const Icon(Icons.fingerprint),
                    label: const Text('الدخول بالبصمة'),
                    onPressed: busy ? null : goBio)),
          ],
          if (msg.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10),
              child: Text(msg,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red))),
          const SizedBox(height: 6),
          const Text('نفس رقم العضوية وكلمة مرور الموقع — لا حساب جديد.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey)),
          const HiddenBrowser(),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, dynamic>? data;
  List alertsList = [];
  String err = '';
  static int _lastGuaranteeCount = 0;

  @override
  void initState() { super.initState(); load(); }

  /// مشاركة كشف مختصر عبر واتساب/البريد (نص من بياناتك الحالية).
  Future<void> _share() async {
    final d = data;
    if (d == null) return;
    final o = d['outstanding'];
    final txt = 'كشف مبرة آل كاظم\n'
        'الاسم: ${d['name'] ?? ''} (عضوية ${d['member_number'] ?? ''})\n'
        'الرصيد الحالي: ${d['balance'] ?? 0} د.ب\n'
        'مجموع الاشتراكات: ${d['total_subscriptions'] ?? 0} د.ب\n'
        'سقف القرض: ${d['max_loan_amount'] ?? 0} د.ب\n'
        '${o != null ? 'القرض القائم: ${o['agreement_no']} — المتبقي ${o['remaining']} د.ب\n' : 'لا قرض قائم.\n'}'
        'بتاريخ: ${DateTime.now().toString().substring(0, 10)}';
    await Share.share(txt, subject: 'كشف مبرة آل كاظم');
  }

  Future<void> load() async {
    try {
      final j = await Api.balance();
      if (j['ok'] == true) {
        Api.isAdmin = j['is_admin'] == true;
        // التذكير الشهري حسب إعدادات العضو (افتراضي مفعّل)
        final prefs = await SharedPreferences.getInstance();
        if ((prefs.getString('remind') ?? 'on') == 'on') {
          await Notif.syncMonthly(j['outstanding'] != null);
        } else {
          await Notif.cancelMonthly();
        }
        // تنبيهات ذكية من البيانات نفسها
        final al = <Map<String, String>>[];
        final o = j['outstanding'];
        if (o is Map) {
          final st = '${o['status'] ?? ''}';
          if (st == 'delinquent' || st == 'default') {
            al.add({
              't': '⚠️ لديك قسط متأخر',
              's': 'سدد قسطك (${o['agreement_no'] ?? ''}) لتفادي التعثر.',
              'go': 'loans'
            });
          } else if (st == 'guarantor_pending') {
            al.add({
              't': 'طلبك بانتظار الكفيل',
              's': 'تابع موافقة الكفيل من قروضي.',
              'go': 'loans'
            });
          } else if (st == 'review') {
            al.add({
              't': 'طلبك قيد مراجعة الإدارة',
              's': 'تابع حالته من قروضي.',
              'go': 'loans'
            });
          }
        }
        try {
          final s = await Api.subscriptions();
          if (s['ok'] == true) {
            final miss = ((s['last12'] as List?) ?? [])
                .where((m) => (m as Map)['status'] == 'missing')
                .length;
            if (miss > 0) {
              al.add({
                't': 'اشتراكات ناقصة: $miss',
                's': 'لديك شهور غير مسجلة — راجع اشتراكاتي.',
                'go': 'subs'
              });
            }
          }
        } catch (_) {}
        try {
          final gg = await Api.myGuarantees();
          if (gg['ok'] == true && (gg['count'] as num? ?? 0) > 0) {
            final c = (gg['count'] as num).toInt();
            al.add({
              't': 'طلب كفالة بانتظارك ($c)',
              's': 'عضو يطلب كفالتك — راجع قبل الموافقة.',
              'go': 'guarantees'
            });
            // تنبيه فوري مرة واحدة عند زيادة العدد فقط
            if (c > _lastGuaranteeCount) {
              await Notif.instant('🛡️ طلب كفالة بانتظارك',
                  'عضو يطلب كفالتك لقرض — افتح "طلبات الكفالة" للمراجعة.');
            }
            _lastGuaranteeCount = c;
          } else {
            _lastGuaranteeCount = 0;
          }
        } catch (_) {}
        // للإداري: تنبيه بطلبات الاعتماد المعلقة
        if (Api.isAdmin) {
          try {
            final ov = await Api.adminOverview();
            if (ov['ok'] == true) {
              final rc =
                  ((ov['counts'] as Map?) ?? {})['review'] as num? ?? 0;
              if (rc > 0) {
                al.add({
                  't': 'طلبات بانتظار الاعتماد ($rc)',
                  's': 'راجع وصوّت من لوحة الإداري.',
                  'go': 'admin'
                });
              }
            }
          } catch (_) {}
        }
        setState(() {
          data = j;
          alertsList = al;
          err = '';
        });
      } else {
        setState(() => err = (j['msg'] ?? 'خطأ').toString());
      }
    } on FormatException catch (e) {
      // اعتراض الحماية → تحميل عبر شاشة المتصفح المرئية
      if (!e.message.contains('CHALLENGE_AES') || !mounted) {
        setState(() => err = 'تعذر جلب الرصيد:\n$e');
        return;
      }
      setState(() => err = '');
      final raw = await Navigator.push(context, MaterialPageRoute(
          builder: (_) => Directionality(
              textDirection: TextDirection.rtl,
              child: ApiLoaderScreen(
                  method: 'GET', path: Api.u('/api/balance.php')))));
      if (raw == null || (raw as String).isEmpty) {
        setState(() => err = 'تعذر تحميل الرصيد — حاول مجدداً.');
        return;
      }
      try {
        final j =
            jsonDecode(raw as String) as Map<String, dynamic>;
        if (j['ok'] == true) {
          setState(() {
            data = j;
            err = '';
          });
        } else {
          setState(() => err = (j['msg'] ?? 'خطأ').toString());
        }
      } catch (e2) {
        setState(() => err = 'تعذر جلب الرصيد:\n$e2');
      }
    } catch (e) {
      debugPrint('BALANCE_ERR: $e');
      setState(() => err = 'تعذر جلب الرصيد:\n$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    return Scaffold(
      appBar: AppBar(title: const Text('مبرة آل كاظم'), actions: [
        IconButton(icon: const Icon(Icons.refresh), onPressed: load),
        IconButton(
            icon: const Icon(Icons.share),
            tooltip: 'مشاركة الكشف',
            onPressed: data == null ? null : _share),
        IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'الإعدادات',
            onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const Directionality(
                            textDirection: TextDirection.rtl,
                            child: SettingsScreen())))
                .then((_) => load())),
        IconButton(icon: const Icon(Icons.logout), onPressed: () async {
          await Api.logout();
          if (context.mounted) Navigator.pushReplacement(context,
              MaterialPageRoute(builder: (_) => const Directionality(textDirection: TextDirection.rtl, child: LoginScreen())));
        }),
      ]),
      body: Stack(children: [
        const Positioned(
            left: 0, top: 0, width: 1, height: 1, child: HiddenBrowser()),
        if (d == null)
          Center(
              child: err.isEmpty
                  ? const CircularProgressIndicator()
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Text(err, textAlign: TextAlign.center)))
        else
          RefreshIndicator(
              onRefresh: load,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Card(child: ListTile(title: Row(children: [
                      Expanded(
                          child: Text('مرحباً ${d['name'] ?? ''}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold))),
                      if (Api.isAdmin)
                        Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                                color: Colors.amber.shade700,
                                borderRadius: BorderRadius.circular(12)),
                            child: const Text('⭐ إداري',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold))),
                    ]),
                    subtitle: Text('عضوية رقم ${d['member_number'] ?? ''}'))),
                for (final a in alertsList)
                  Card(
                      color: Colors.amber.shade50,
                      child: ListTile(
                          leading: const Icon(Icons.notifications_active,
                              color: Colors.orange),
                          title: Text('${a['t']}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold)),
                          subtitle: Text('${a['s']}'),
                          trailing: const Icon(Icons.arrow_back_ios_new,
                              size: 14),
                          onTap: () {
                            final go = '${a['go']}';
                            final Widget page = go == 'subs'
                                ? const SubsScreen()
                                : go == 'guarantees'
                                    ? const GuaranteesScreen()
                                    : go == 'admin'
                                        ? const AdminScreen()
                                        : const LoansScreen();
                            Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => Directionality(
                                        textDirection:
                                            TextDirection.rtl,
                                        child: page)));
                          })),
                Card(
                    elevation: 4,
                    child: Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                        gradient: const LinearGradient(
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                            colors: [
                              Color(0xFF1C5239),
                              Color(0xFF103A26)
                            ]),
                        borderRadius: BorderRadius.circular(20)),
                    child: Column(children: [
                      const Text('الرصيد الحالي',
                          style: TextStyle(color: Colors.white70)),
                      Text('${d['balance'] ?? 0} د.ب',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 36,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(20)),
                          child: Text(
                              'اشتراكاتك: ${d['total_subscriptions'] ?? 0} • سقف القرض: ${d['max_loan_amount'] ?? 0}',
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 12))),
                    ]))),
                if (d['outstanding'] != null)
                  Card(color: Colors.orange.shade50, child: ListTile(
                      title: const Text('عليك قرض قائم'),
                      subtitle: Text(
                          '${d['outstanding']['agreement_no']} — المتبقي ${d['outstanding']['remaining']} د.ب'))),
                const SizedBox(height: 10),
                SizedBox(width: double.infinity, child: FilledButton.icon(
                    icon: const Icon(Icons.add_card),
                    label: const Text('طلب قرض جديد'),
                    onPressed: (d['can_request_loan'] == true)
                        ? () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => Directionality(
                                        textDirection:
                                            TextDirection.rtl,
                                        child: LoanScreen(
                                            maxLoan: (d['max_loan_amount']
                                                        as num?)
                                                    ?.toDouble() ??
                                                0,
                                            maxInstall: (d[
                                                        'max_install_months']
                                                    as num?)
                                                    ?.toInt() ??
                                                5))))
                            .then((_) => load())
                        : null)),
                if (d['can_request_loan'] != true)
                  const Padding(padding: EdgeInsets.only(top: 8),
                      child: Text('لا يمكنك طلب قرض الآن (عليك قرض قائم أو سقفك صفر أو التمويل متوقف).',
                          style: TextStyle(fontSize: 12, color: Colors.grey))),
                const SizedBox(height: 8),
                const Text('خدماتي', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 2.4,
                    children: [
                      _svc(context, Icons.list_alt, 'قروضي وحالتها',
                          const LoansScreen()),
                      _svc(context, Icons.calendar_month, 'اشتراكاتي',
                          const SubsScreen()),
                      _svc(context, Icons.campaign, 'إعلانات المبرة',
                          const NewsScreen()),
                      _svc(context, Icons.lock_reset, 'تغيير كلمة المرور',
                          const PasswordScreen()),
                      _svc(context, Icons.volunteer_activism, 'طلب مساعدة',
                          const HelpScreen()),
                      _svc(context, Icons.photo_library, 'فعاليات المبرة',
                          const EventsScreen()),
                      _svc(context, Icons.verified, 'براءة الذمة',
                          const ClearanceScreen()),
                      if (!Api.isAdmin)
                        _svc(context, Icons.chat, 'محادثة الإدارة',
                            const ChatScreen()),
                      _svc(context, Icons.handshake, 'طلبات الكفالة',
                          const GuaranteesScreen()),
                      _svc(context, Icons.payments, 'إشعار دفع',
                          const PayScreen()),
                      if (Api.isAdmin)
                        _svc(context, Icons.admin_panel_settings,
                            'لوحة الإداري', const AdminScreen()),
                      _svc(
                          context,
                          Icons.calculate,
                          'حاسبة القرض',
                          CalcScreen(
                              maxLoan: (d['max_loan_amount'] as num?)
                                      ?.toDouble() ??
                                  0,
                              maxInstall:
                                  (d['max_install_months'] as num?)?.toInt() ??
                                      5)),
                      _svc(context, Icons.settings, 'الإعدادات',
                          const SettingsScreen()),
                    ]),
              ])),
      ]),
    );
  }
}

Widget _svc(
    BuildContext context, IconData icon, String label, Widget page) {
  final cs = Theme.of(context).colorScheme;
  return Card(
    elevation: 2,
    child: InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => Directionality(
                  textDirection: TextDirection.rtl, child: page))),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Row(children: [
          Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(14)),
              child: Icon(icon, color: cs.onPrimaryContainer, size: 22)),
          const SizedBox(width: 9),
          Expanded(
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700))),
          Icon(Icons.arrow_back_ios_new,
              size: 14, color: cs.outline),
        ]),
      ),
    ),
  );
}

/// مسميات الحالات مطابقة للموقع تماماً (statusMeta في includes/functions.php).
String loanStatusAr(String s) {
  switch (s) {
    case 'review':
      return 'قيد المراجعة';
    case 'guarantor_pending':
      return 'بانتظار موافقة الكفيل';
    case 'guarantor_rejected':
      return 'رفض الكفيل الضمان';
    case 'approved':
      return 'تمت الموافقة';
    case 'active':
      return 'مصروف (نشط)';
    case 'delinquent':
      return 'متعثر';
    case 'done':
      return 'مسدد بالكامل';
    case 'rejected':
      return 'مرفوض';
    case 'default':
      return 'متعذر';
    default:
      return 'قيد المراجعة';
  }
}

class LoansScreen extends StatefulWidget {
  const LoansScreen({super.key});
  @override
  State<LoansScreen> createState() => _LoansScreenState();
}

class _LoansScreenState extends State<LoansScreen> {
  List loans = [];
  String err = '';
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      err = '';
    });
    final j = await fetchWithFallback(
        context, Api.myLoans, 'GET', Api.u('/api/my_loans.php'));
    if (!mounted) return;
    if (j == null) {
      setState(() {
        err = 'تعذر التحميل — حاول مجدداً.';
        loading = false;
      });
    } else if (j['ok'] == true) {
      setState(() {
        loans = (j['loans'] as List?) ?? [];
        loading = false;
      });
    } else {
      setState(() {
        err = (j['msg'] ?? 'خطأ').toString();
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('قروضي')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : err.isNotEmpty
              ? Center(child: Text(err))
              : loans.isEmpty
                  ? const Center(child: Text('لا توجد قروض مسجلة.'))
                  : RefreshIndicator(
                      onRefresh: load,
                      child: ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: loans.length,
                          itemBuilder: (_, i) {
                            final l = loans[i] as Map;
                            return Card(
                                child: ListTile(
                                    leading: Container(
                                        width: 14,
                                        height: 14,
                                        decoration: BoxDecoration(
                                            color: loanStatusColor(
                                                '${l['status']}'),
                                            shape: BoxShape.circle)),
                                    title: Text(
                                        '${l['agreement_no']} — ${l['amount']} د.ب'),
                                    subtitle: Text(
                                        '${loanStatusAr('${l['status']}')}\nالمدفوع ${l['paid']} • المتبقي ${l['remaining']}'),
                                    isThreeLine: true));
                          })),
    );
  }
}

class SubsScreen extends StatefulWidget {
  const SubsScreen({super.key});
  @override
  State<SubsScreen> createState() => _SubsScreenState();
}

class _SubsScreenState extends State<SubsScreen> {
  List months = [];
  String err = '';
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      err = '';
    });
    final j = await fetchWithFallback(
        context, Api.subscriptions, 'GET', Api.u('/api/subscriptions.php'));
    if (!mounted) return;
    if (j == null) {
      setState(() {
        err = 'تعذر التحميل — حاول مجدداً.';
        loading = false;
      });
    } else if (j['ok'] == true) {
      setState(() {
        months = (j['last12'] as List?) ?? [];
        loading = false;
      });
    } else {
      setState(() {
        err = (j['msg'] ?? 'خطأ').toString();
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('اشتراكاتي (آخر 12 شهر)')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : err.isNotEmpty
              ? Center(child: Text(err))
              : RefreshIndicator(
                  onRefresh: load,
                  child: ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: months.length,
                      itemBuilder: (_, i) {
                        final m = months[i] as Map;
                        final paid = m['status'] == 'paid';
                        return Card(
                            child: ListTile(
                                leading: Icon(
                                    paid
                                        ? Icons.check_circle
                                        : Icons.pending,
                                    color: paid
                                        ? Colors.green
                                        : Colors.orange),
                                title: Text('${m['month']}'),
                                subtitle: Text(paid
                                    ? 'مدفوع ${m['amount']} د.ب'
                                    : 'غير مسجل')));
                      })),
    );
  }
}

class NewsScreen extends StatefulWidget {
  const NewsScreen({super.key});
  @override
  State<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends State<NewsScreen> {
  List items = [];
  String err = '';
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      err = '';
    });
    final j = await fetchWithFallback(
        context, Api.announcements, 'GET', Api.u('/api/announcements.php'));
    if (!mounted) return;
    if (j == null) {
      setState(() {
        err = 'تعذر التحميل — حاول مجدداً.';
        loading = false;
      });
    } else if (j['ok'] == true) {
      setState(() {
        items = (j['announcements'] as List?) ?? [];
        loading = false;
      });
    } else {
      setState(() {
        err = (j['msg'] ?? 'خطأ').toString();
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إعلانات المبرة')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : err.isNotEmpty
              ? Center(child: Text(err))
              : items.isEmpty
                  ? const Center(child: Text('لا توجد إعلانات حالياً.'))
                  : RefreshIndicator(
                      onRefresh: load,
                      child: ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: items.length,
                          itemBuilder: (_, i) {
                            final a = items[i] as Map;
                            return Card(
                                child: ListTile(
                                    title: Text('${a['title']}'),
                                    subtitle: Text(
                                        '${a['date'] ?? ''}\n${a['body'] ?? ''}'),
                                    isThreeLine: true));
                          })),
    );
  }
}

class PasswordScreen extends StatefulWidget {
  const PasswordScreen({super.key});
  @override
  State<PasswordScreen> createState() => _PasswordScreenState();
}

class _PasswordScreenState extends State<PasswordScreen> {
  final c1 = TextEditingController();
  final c2 = TextEditingController();
  final c3 = TextEditingController();
  String msg = '';
  bool busy = false;

  Future<void> send() async {
    setState(() {
      busy = true;
      msg = '';
    });
    try {
      final j = await Api.changePassword(
          c1.text, c2.text, c3.text.isEmpty ? c2.text : c3.text);
      setState(
          () => msg = (j['ok'] == true) ? '✅ ${j['msg']}' : '❌ ${j['msg']}');
    } on FormatException catch (e) {
      if (!e.message.contains('CHALLENGE_AES') || !mounted) {
        setState(() => msg = 'تعذر الإرسال: $e');
        setState(() => busy = false);
        return;
      }
      final txt = await _loaderText(context, 'POST',
          Api.u('/api/change_password.php'), {
        'token': Api.token,
        'current_password': c1.text,
        'new_password': c2.text,
        'new_password2': c3.text.isEmpty ? c2.text : c3.text,
      });
      if (txt == null) {
        setState(() => msg = 'تعذر الإرسال — حاول مجدداً.');
      } else {
        try {
          final j = jsonDecode(txt) as Map<String, dynamic>;
          setState(() => msg =
              (j['ok'] == true) ? '✅ ${j['msg']}' : '❌ ${j['msg']}');
        } catch (e2) {
          setState(() => msg = 'تعذر الإرسال: $e2');
        }
      }
    } catch (e) {
      setState(() => msg = 'تعذر الإرسال: $e');
    }
    setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تغيير كلمة المرور')),
      body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            TextField(
                controller: c1,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'كلمة المرور الحالية',
                    border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(
                controller: c2,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'الجديدة (6 أحرف + حرف ورقم)',
                    border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(
                controller: c3,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'تأكيد الجديدة',
                    border: OutlineInputBorder())),
            const SizedBox(height: 12),
            SizedBox(
                width: double.infinity,
                child: FilledButton(
                    onPressed: busy ? null : send,
                    child: Text(busy ? 'جارٍ الحفظ…' : 'حفظ'))),
            if (msg.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(msg)),
          ])),
    );
  }
}

const List<String> kHelpSubjects = [
  'مساعدة زواج',
  'مساعدة ولادة مولود جديد',
  'مساعدة علاج',
  'الضائقة المالية الشديدة',
];

/// لون كل حالة (مطابق لروح ألوان الموقع).
Color loanStatusColor(String s) {
  switch (s) {
    case 'done':
      return Colors.green;
    case 'active':
    case 'approved':
      return Colors.blue;
    case 'delinquent':
    case 'default':
    case 'rejected':
    case 'guarantor_rejected':
      return Colors.red;
    default:
      return Colors.orange;
  }
}

String helpStatusAr(Map h) {
  final ap = '${h['approval'] ?? 'pending'}';
  if (ap == 'approved') return 'مقبول ✅';
  if (ap == 'rejected') return 'مرفوض';
  return 'قيد المراجعة';
}

class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});
  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  String subject = kHelpSubjects.first;
  final msgC = TextEditingController();
  List items = [];
  String msg = '';
  String err = '';
  bool loading = true;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<Map<String, dynamic>?> _viaLoader(
      String method, String path, Map<String, dynamic> body) async {
    if (!mounted) return null;
    final txt = await _loaderText(context, method, path, body);
    if (txt == null) return null;
    try {
      return jsonDecode(txt) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      err = '';
    });
    Map<String, dynamic>? j;
    try {
      j = await Api.myHelp();
    } on FormatException catch (e) {
      if (e.message.contains('CHALLENGE_AES')) {
        j = await _viaLoader('GET', Api.u('/api/my_help.php'), {});
      }
    } catch (_) {}
    if (!mounted) return;
    if (j == null) {
      setState(() {
        err = 'تعذر التحميل — حاول مجدداً.';
        loading = false;
      });
    } else {
      setState(() {
        items = (j!['requests'] as List?) ?? [];
        loading = false;
      });
    }
  }

  Future<void> send() async {
    if (msgC.text.trim().length < 10) {
      setState(() => msg = 'اشرح حالتك ببضع كلمات (10 أحرف على الأقل).');
      return;
    }
    setState(() {
      busy = true;
      msg = '';
    });
    Map<String, dynamic>? j;
    try {
      j = await Api.helpApply(subject, msgC.text.trim());
    } on FormatException catch (e) {
      if (e.message.contains('CHALLENGE_AES')) {
        j = await _viaLoader('POST', Api.u('/api/help_apply.php'), {
          'token': Api.token,
          'subject': subject,
          'message': msgC.text.trim(),
        });
      }
    } catch (e) {
      setState(() => msg = 'تعذر الإرسال: $e');
      setState(() => busy = false);
      return;
    }
    if (!mounted) return;
    if (j == null) {
      setState(() => msg = 'تعذر الإرسال — حاول مجدداً.');
    } else if (j!['ok'] == true) {
      setState(() => msg = '✅ ${j!['msg']}');
      msgC.clear();
      await load();
    } else {
      setState(() => msg = '❌ ${j!['msg'] ?? 'خطأ'}');
    }
    setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('طلب مساعدة')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: load,
              child: ListView(padding: const EdgeInsets.all(12), children: [
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.stretch,
                            children: [
                              const Text('طلب جديد',
                                  style:
                                      TextStyle(fontWeight: FontWeight.bold)),
                              const SizedBox(height: 8),
                              DropdownButtonFormField<String>(
                                  value: subject,
                                  items: kHelpSubjects
                                      .map((s) => DropdownMenuItem(
                                          value: s, child: Text(s)))
                                      .toList(),
                                  onChanged: (v) => setState(
                                      () => subject = v ?? subject),
                                  decoration: const InputDecoration(
                                      labelText: 'نوع المساعدة',
                                      border: OutlineInputBorder())),
                              const SizedBox(height: 8),
                              TextField(
                                  controller: msgC,
                                  maxLines: 3,
                                  decoration: const InputDecoration(
                                      labelText: 'اشرح حالتك',
                                      border: OutlineInputBorder())),
                              const SizedBox(height: 8),
                              FilledButton(
                                  onPressed: busy ? null : send,
                                  child: Text(busy
                                      ? 'جارٍ الإرسال…'
                                      : 'إرسال الطلب')),
                              if (msg.isNotEmpty)
                                Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Text(msg)),
                            ]))),
                const SizedBox(height: 8),
                const Text('طلباتي السابقة',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                if (items.isEmpty)
                  const Padding(
                      padding: EdgeInsets.all(8),
                      child: Text('لا توجد طلبات بعد.')),
                for (final h in items)
                  Card(
                      child: ListTile(
                          title: Text('${(h as Map)['subject']}'),
                          subtitle: Text(
                              '${helpStatusAr(h)}\n${h['message'] ?? ''}${h['reply'] != null && '${h['reply']}'.isNotEmpty ? '\nرد الإدارة: ${h['reply']}' : ''}'),
                          isThreeLine: true)),
              ])),
    );
  }
}

/// عارض صفحات الموقع داخل التطبيق (للصور والمحتوى الغني) — يشارك كوكيز التحقق.
class SitePageScreen extends StatefulWidget {
  final String url;
  final String title;
  const SitePageScreen({super.key, required this.url, required this.title});
  @override
  State<SitePageScreen> createState() => _SitePageScreenState();
}

class _SitePageScreenState extends State<SitePageScreen> {
  late final WebViewController ctrl;
  @override
  void initState() {
    super.initState();
    ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: WebViewWidget(controller: ctrl),
    );
  }
}

class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key});
  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  List items = [];
  String err = '';
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      err = '';
    });
    final j = await fetchWithFallback(
        context, Api.events, 'GET', Api.u('/api/events.php'));
    if (!mounted) return;
    if (j == null) {
      setState(() {
        err = 'تعذر التحميل — حاول مجدداً.';
        loading = false;
      });
    } else if (j['ok'] == true) {
      setState(() {
        items = (j['events'] as List?) ?? [];
        loading = false;
      });
    } else {
      setState(() {
        err = (j['msg'] ?? 'خطأ').toString();
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('فعاليات المبرة')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : err.isNotEmpty
              ? Center(child: Text(err))
              : items.isEmpty
                  ? const Center(child: Text('لا توجد فعاليات منشورة.'))
                  : RefreshIndicator(
                      onRefresh: load,
                      child: ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: items.length,
                          itemBuilder: (_, i) {
                            final e = items[i] as Map;
                            final photos =
                                (e['photos'] as List?) ?? [];
                            return Card(
                                child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if ('${e['pinned']}' == 'true')
                                            const Text('📌 مثبتة',
                                                style: TextStyle(
                                                    color: Colors.orange)),
                                          Text('${e['title']}',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 16)),
                                          Text(
                                              '${e['date'] ?? ''} ${e['year'] ?? ''}',
                                              style: const TextStyle(
                                                  color: Colors.grey,
                                                  fontSize: 12)),
                                          const SizedBox(height: 6),
                                          Text('${e['description'] ?? ''}'),
                                          if (photos.isNotEmpty)
                                            Align(
                                                alignment:
                                                    Alignment.centerLeft,
                                                child: TextButton.icon(
                                                    icon: const Icon(
                                                        Icons.photo),
                                                    label: Text(
                                                        'عرض الصور (${photos.length})'),
                                                    onPressed: () =>
                                                        Navigator.push(
                                                            context,
                                                            MaterialPageRoute(
                                                                builder: (_) => const Directionality(
                                                                    textDirection:
                                                                        TextDirection
                                                                            .rtl,
                                                                    child: SitePageScreen(
                                                                        url:
                                                                            '$kBaseUrl/events.php',
                                                                        title:
                                                                            'صور الفعاليات')))))),
                                        ])));
                          })),
    );
  }
}

class ClearanceScreen extends StatefulWidget {
  const ClearanceScreen({super.key});
  @override
  State<ClearanceScreen> createState() => _ClearanceScreenState();
}

class _ClearanceScreenState extends State<ClearanceScreen> {
  Map<String, dynamic>? data;
  String err = '';
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      err = '';
    });
    final j = await fetchWithFallback(
        context, Api.clearance, 'GET', Api.u('/api/clearance.php'));
    if (!mounted) return;
    if (j == null) {
      setState(() {
        err = 'تعذر التحميل — حاول مجدداً.';
        loading = false;
      });
    } else if (j['ok'] == true) {
      setState(() {
        data = j;
        loading = false;
      });
    } else {
      setState(() {
        err = (j['msg'] ?? 'خطأ').toString();
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('براءة الذمة')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : err.isNotEmpty
              ? Center(child: Text(err))
              : RefreshIndicator(
                  onRefresh: load,
                  child: ListView(padding: const EdgeInsets.all(12), children: [
                    Card(
                        color: (data!['is_clear'] == true)
                            ? Colors.green.shade50
                            : Colors.orange.shade50,
                        child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(children: [
                              Icon(
                                  (data!['is_clear'] == true)
                                      ? Icons.verified
                                      : Icons.warning_amber,
                                  size: 48,
                                  color: (data!['is_clear'] == true)
                                      ? Colors.green
                                      : Colors.orange),
                              const SizedBox(height: 8),
                              Text(
                                  (data!['is_clear'] == true)
                                      ? 'وضعك سليم — لا التزامات ✅'
                                      : 'عليك التزامات',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 17)),
                              if ('${data!['reason'] ?? ''}'.isNotEmpty)
                                Padding(
                                    padding:
                                        const EdgeInsets.only(top: 6),
                                    child:
                                        Text('${data!['reason']}')),
                              Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                      'الرصيد ${data!['balance']} • الاشتراكات ${data!['subscriptions_total']}',
                                      style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey))),
                              Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text('${data!['note'] ?? ''}',
                                      style: const TextStyle(fontSize: 12))),
                            ]))),
                    const SizedBox(height: 8),
                    const Text('شهاداتي السابقة',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    ...((data!['history'] as List?) ?? []).map((h) => Card(
                        child: ListTile(
                            leading: const Icon(Icons.description),
                            title: Text(
                                'شهادة رقم ${(h as Map)['cert_number']}'),
                            subtitle:
                                Text('بتاريخ ${h['date'] ?? ''}')))),
                  ])),
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final List msgs = [];
  final inputC = TextEditingController();
  final scrollC = ScrollController();
  Timer? poll;
  bool busy = false;
  String err = '';

  @override
  void initState() {
    super.initState();
    _load();
    // تحديث كل 8 ثواني أثناء فتح الدردشة فقط (خفيف على الاستضافة)
    poll = Timer.periodic(const Duration(seconds: 8), (_) => _poll());
  }

  @override
  void dispose() {
    poll?.cancel();
    inputC.dispose();
    scrollC.dispose();
    super.dispose();
  }

  void _scrollDown() {
    Future.delayed(const Duration(milliseconds: 200), () {
      if (scrollC.hasClients) {
        scrollC.animateTo(scrollC.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut);
      }
    });
  }

  Future<Map<String, dynamic>?> _withLoader(
      Future<Map<String, dynamic>> Function() direct,
      String method,
      String path,
      Map<String, dynamic> body) async {
    try {
      return await direct();
    } on FormatException catch (e) {
      if (!e.message.contains('CHALLENGE_AES') || !mounted) return null;
      final txt = await _loaderText(context, method, path, body);
      if (txt == null) return null;
      try {
        return jsonDecode(txt) as Map<String, dynamic>;
      } catch (_) {
        return null;
      }
    }
  }

  Future<void> _load() async {
    final j = await _withLoader(
        () => Api.chatHistory(), 'GET', Api.u('/api/msg_history.php'), {});
    if (!mounted) return;
    if (j != null && j['ok'] == true) {
      setState(() {
        msgs.clear();
        msgs.addAll((j['messages'] as List?) ?? []);
        err = '';
      });
      _scrollDown();
    } else if (msgs.isEmpty) {
      setState(() => err = 'تعذر تحميل المحادثة.');
    }
  }

  Future<void> _poll() async {
    if (!mounted || busy) return;
    final lastId =
        msgs.isEmpty ? 0 : ((msgs.last as Map)['id'] as int? ?? 0);
    Map<String, dynamic>? j;
    try {
      j = await Api.chatHistory(after: lastId);
    } on FormatException {
      return; // تُجلب مع التحديث اليدوي لاحقاً
    } catch (_) {
      return;
    }
    if (!mounted || j == null || j['ok'] != true) return;
    final fresh = (j['messages'] as List?) ?? [];
    if (fresh.isEmpty) return;
    var adminReply = false;
    setState(() {
      for (final m in fresh) {
        msgs.add(m);
        if ((m as Map)['mine'] != true) adminReply = true;
      }
    });
    _scrollDown();
    if (adminReply) {
      await Notif.instant('مبرة آل كاظم', 'وصلك رد جديد من الإدارة.');
    }
  }

  /// مسح كامل المحادثة بتأكيد مسبق (تُؤرشف من الطرفين مثل حذف الموقع).
  Future<void> _clearChat() async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (d) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
                title: const Text('مسح المحادثة؟'),
                content: const Text(
                    'سيتم مسح كل الرسائل نهائياً (عندك وعند الإدارة). متابعة؟'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(d, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(d, true),
                      child: const Text('مسح الكل')),
                ])));
    if (ok != true || !mounted) return;
    Map<String, dynamic>? j;
    try {
      j = await Api.chatClear();
    } on FormatException catch (e) {
      if (e.message.contains('CHALLENGE_AES') && mounted) {
        final txt = await _loaderText(context, 'POST',
            Api.u('/api/msg_clear.php'), {
          'token': Api.token,
          'confirm': 'yes',
        });
        if (txt != null) {
          try {
            j = jsonDecode(txt) as Map<String, dynamic>;
          } catch (_) {}
        }
      }
    } catch (_) {}
    if (!mounted) return;
    if (j != null && j['ok'] == true) {
      setState(() => msgs.clear());
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم مسح المحادثة.')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر المسح — حاول مجدداً.')));
    }
  }

  Future<void> _send() async {    final t = inputC.text.trim();
    if (t.isEmpty || busy) return;
    setState(() => busy = true);
    Map<String, dynamic>? j;
    String? failWhy;
    try {
      j = await _withLoader(() => Api.chatSend(t), 'POST',
          Api.u('/api/msg_send.php'), {'token': Api.token, 'message': t});
    } catch (e) {
      failWhy = '$e';
    }
    if (!mounted) return;
    setState(() => busy = false);
    if (j == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(failWhy == null
              ? 'تعذر الإرسال — حاول مجدداً.'
              : 'تعذر الإرسال: $failWhy')));
      return;
    }
    inputC.clear();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('محادثة الإدارة'), actions: [
        IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث',
            onPressed: _load),
        IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'مسح المحادثة',
            onPressed: _clearChat),
      ]),
      body: Column(children: [
        Expanded(
            child: msgs.isEmpty
                ? Center(
                    child: Text(err.isEmpty
                        ? 'اكتب 0 لعرض قائمة المساعد، أو راسل الإدارة مباشرة.'
                        : err))
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.builder(
                    controller: scrollC,
                    padding: const EdgeInsets.all(10),
                    itemCount: msgs.length,
                    itemBuilder: (_, i) {
                      final m = msgs[i] as Map;
                      final mine = m['mine'] == true;
                      return Align(
                          alignment: mine
                              ? Alignment.centerLeft
                              : Alignment.centerRight,
                          child: Container(
                              margin:
                                  const EdgeInsets.symmetric(vertical: 4),
                              padding: const EdgeInsets.all(10),
                              constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.of(context).size.width *
                                          0.75),
                              decoration: BoxDecoration(
                                  color: mine
                                      ? const Color(0xFF1C5239)
                                      : Colors.grey.shade200,
                                  borderRadius: BorderRadius.circular(12)),
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text('${m['text'] ?? ''}',
                                        style: TextStyle(
                                            color: mine
                                                ? Colors.white
                                                : Colors.black87)),
                                    const SizedBox(height: 4),
                                    Text('${m['time'] ?? ''}',
                                        style: TextStyle(
                                            fontSize: 10,
                                            color: mine
                                                ? Colors.white70
                                                : Colors.grey)),
                                  ])));
                    }))),
        const Divider(height: 1),
        Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(
                  child: TextField(
                      controller: inputC,
                      minLines: 1,
                      maxLines: 3,
                      decoration: const InputDecoration(
                          hintText: 'اكتب رسالتك… (0 للقائمة)',
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8)))),
              const SizedBox(width: 8),
              IconButton.filled(
                  icon: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.send),
                  onPressed: busy ? null : _send),
            ])),
      ]),
    );
  }
}

/// حاسبة القرض (تعمل بدون إنترنت): تحسب القسط الشهري + الاشتراك الإلزامي.
class CalcScreen extends StatefulWidget {
  final double maxLoan;
  final int maxInstall;
  const CalcScreen(
      {super.key, required this.maxLoan, required this.maxInstall});
  @override
  State<CalcScreen> createState() => _CalcScreenState();
}

class _CalcScreenState extends State<CalcScreen> {
  final amtC = TextEditingController();
  final monC = TextEditingController();
  String out = '';
  double? lastAmt;
  int? lastMon;

  void calc() {
    final amt = double.tryParse(amtC.text.trim()) ?? 0;
    final mon = int.tryParse(monC.text.trim()) ?? 0;
    if (amt <= 0 || mon <= 0) {
      setState(() => out = 'أدخل مبلغاً وعدد شهور صحيحين.');
      return;
    }
    final base = (amt / mon * 100).round() / 100;
    final total = base + 5;
    final warns = <String>[];
    if (amt > widget.maxLoan) {
      warns.add(
          '⚠️ يتجاوز سقفك (${widget.maxLoan} د.ب) — سيُرفض الطلب.');
    }
    if (mon > widget.maxInstall) {
      warns.add('⚠️ يتجاوز سقف المدة (${widget.maxInstall} شهر).');
    }
    if (amt > 100) warns.add('ℹ️ فوق 100 د.ب يتطلب ضامناً.');
    lastAmt = amt;
    lastMon = mon;
    setState(() => out = 'القسط الأساسي: $base د.ب\n'
        '+ الاشتراك الشهري: 5 د.ب\n'
        '= الإجمالي شهرياً: $total د.ب\n'
        'إجمالي المدفوع: ${(total * mon * 100).round() / 100} د.ب'
        '${warns.isEmpty ? '' : '\n\n' + warns.join('\n')}');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('حاسبة القرض')),
      body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            Text(
                'سقفك: ${widget.maxLoan} د.ب • حتى ${widget.maxInstall} شهر',
                style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 10),
            TextField(
                controller: amtC,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'مبلغ القرض (د.ب)',
                    border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(
                controller: monC,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'عدد الأقساط (شهور)',
                    border: OutlineInputBorder())),
            const SizedBox(height: 12),
            SizedBox(
                width: double.infinity,
                child: FilledButton(
                    onPressed: calc, child: const Text('احسب'))),
            if (out.isNotEmpty)
              Card(
                  margin: const EdgeInsets.only(top: 12),
                  child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.stretch,
                          children: [
                            Text(out,
                                style:
                                    const TextStyle(fontSize: 15)),
                            if (lastAmt != null && lastMon != null)
                              Padding(
                                  padding:
                                      const EdgeInsets.only(top: 10),
                                  child: FilledButton.tonalIcon(
                                      icon: const Icon(
                                          Icons.assignment_turned_in),
                                      label: const Text(
                                          'استخدام في طلب القرض'),
                                      onPressed: () =>
                                          Navigator.pop(context, {
                                            'amount': lastAmt,
                                            'months': lastMon,
                                          }))),
                          ]))),
          ])),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool dark = false;
  bool remind = true;
  bool bio = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      dark = (p.getString('theme') ?? 'light') == 'dark';
      remind = (p.getString('remind') ?? 'on') == 'on';
    });
    final b = await Bio.hasSaved;
    if (mounted) setState(() => bio = b);
  }

  Future<void> _setDark(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('theme', v ? 'dark' : 'light');
    appThemeMode.value = v ? ThemeMode.dark : ThemeMode.light;
    setState(() => dark = v);
  }

  Future<void> _setRemind(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('remind', v ? 'on' : 'off');
    if (!v) await Notif.cancelMonthly();
    setState(() => remind = v);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(v
              ? 'تم تفعيل التذكير الشهري (يطبق عند تحديث الرصيد).'
              : 'تم إيقاف التذكير الشهري.')));
    }
  }

  Future<void> _disableBio() async {
    await Bio.clear();
    setState(() => bio = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(
            child: SwitchListTile(
                secondary: const Icon(Icons.dark_mode),
                title: const Text('الوضع الليلي'),
                value: dark,
                onChanged: _setDark)),
        Card(
            child: SwitchListTile(
                secondary: const Icon(Icons.notifications_active),
                title: const Text('التذكير الشهري بالسداد'),
                subtitle:
                    const Text('تنبيه يوم 1 الساعة 9 صباحاً عند وجود قرض'),
                value: remind,
                onChanged: _setRemind)),
        Card(
            child: ListTile(
                leading: const Icon(Icons.fingerprint),
                title: const Text('الدخول بالبصمة'),
                subtitle: Text(bio
                    ? 'مفعلة على هذا الجهاز'
                    : 'غير مفعلة — سجل الخروج ثم ادخل بكلمة المرور لتفعيلها'),
                trailing: bio
                    ? TextButton(
                        onPressed: _disableBio,
                        child: const Text('إيقاف'))
                    : null)),
        const SizedBox(height: 8),
        SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
                icon: const Icon(Icons.logout),
                label: const Text('تسجيل الخروج'),
                onPressed: () async {
                  await Api.logout();
                  if (context.mounted) {
                    Navigator.pushAndRemoveUntil(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const Directionality(
                                textDirection: TextDirection.rtl,
                                child: LoginScreen())),
                        (_) => false);
                  }
                })),
        const SizedBox(height: 8),
        const Center(
            child: Text('مبرة آل كاظم — v1.0',
                style: TextStyle(color: Colors.grey, fontSize: 12))),
      ]),
    );
  }
}

/// طلبات الكفالة: أعضاء اختاروني ضامناً — أوافق أو أرفض من التطبيق.
class GuaranteesScreen extends StatefulWidget {
  const GuaranteesScreen({super.key});
  @override
  State<GuaranteesScreen> createState() => _GuaranteesScreenState();
}

class _GuaranteesScreenState extends State<GuaranteesScreen> {
  List items = [];
  String err = '';
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      err = '';
    });
    final j = await fetchWithFallback(
        context, Api.myGuarantees, 'GET', Api.u('/api/my_guarantees.php'));
    if (!mounted) return;
    if (j == null) {
      setState(() {
        err = 'تعذر التحميل — حاول مجدداً.';
        loading = false;
      });
    } else if (j['ok'] == true) {
      setState(() {
        items = (j['pending'] as List?) ?? [];
        loading = false;
      });
    } else {
      setState(() {
        err = (j['msg'] ?? 'خطأ').toString();
        loading = false;
      });
    }
  }

  Future<void> respond(Map g, String decision) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (d) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
                title: Text(decision == 'approve'
                    ? 'تأكيد الموافقة؟'
                    : 'تأكيد الرفض؟'),
                content: Text(decision == 'approve'
                    ? 'ستصبح ضامناً لقرض ${g['applicant_name']} (${g['amount']} د.ب). هذا التزام حقيقي — متابعة؟'
                    : 'سيُرفض طلب ${g['applicant_name']} ويعود له لاختيار كفيل آخر. متابعة؟'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(d, false),
                      child: const Text('تراجع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(d, true),
                      child: Text(
                          decision == 'approve' ? 'أوافق' : 'أرفض')),
                ])));
    if (ok != true || !mounted) return;
    Map<String, dynamic>? j;
    try {
      j = await Api.guaranteeRespond('${g['loan_id']}', decision);
    } on FormatException catch (e) {
      if (e.message.contains('CHALLENGE_AES') && mounted) {
        final txt = await _loaderText(context, 'POST',
            Api.u('/api/guarantee_respond.php'), {
          'token': Api.token,
          'loan_id': '${g['loan_id']}',
          'decision': decision,
        });
        if (txt != null) {
          try {
            j = jsonDecode(txt) as Map<String, dynamic>;
          } catch (_) {}
        }
      }
    } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(j != null && j['ok'] == true
            ? '${j['msg']}'
            : 'تعذر تسجيل الرد — حاول مجدداً.')));
    await load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('طلبات الكفالة')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : err.isNotEmpty
              ? Center(child: Text(err))
              : items.isEmpty
                  ? const Center(
                      child: Text('لا توجد طلبات كفالة بانتظارك.'))
                  : RefreshIndicator(
                      onRefresh: load,
                      child: ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: items.length,
                          itemBuilder: (_, i) {
                            final g = items[i] as Map;
                            return Card(
                                child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                              '${g['applicant_name']} (عضوية ${g['applicant_number']})',
                                              style: const TextStyle(
                                                  fontWeight:
                                                      FontWeight.bold,
                                                  fontSize: 16)),
                                          Text(
                                              'يطلب كفالتك لقرض ${g['amount']} د.ب على ${g['install_count']} شهر (${g['install_value']} شهرياً)'),
                                          if ('${g['purpose'] ?? ''}'
                                              .isNotEmpty)
                                            Text(
                                                'الغرض: ${g['purpose']}',
                                                style: const TextStyle(
                                                    color: Colors.grey)),
                                          Text(
                                              'اتفاقية ${g['agreement_no']} • بتاريخ ${g['date']}',
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey)),
                                          const SizedBox(height: 8),
                                          Row(children: [
                                            Expanded(
                                                child: FilledButton(
                                                    onPressed: () => respond(
                                                        g, 'approve'),
                                                    child: const Text(
                                                        'أوافق على الكفالة'))),
                                            const SizedBox(width: 8),
                                            Expanded(
                                                child:
                                                    OutlinedButton(
                                                        onPressed: () =>
                                                            respond(g,
                                                                'reject'),
                                                        child: const Text(
                                                            'رفض'))),
                                          ]),
                                        ])));
                          })),
    );
  }
}

const List<String> kLoanPurposes = [
  'علاج',
  'زواج',
  'تعليم',
  'ترميم سكن',
  'طارئ عائلي',
  'أخرى',
];

/// لوحة الإداري: عدادات + طلبات قروض معلقة للاعتماد (حسب صلاحياته).
/// إشعارات الدفع المعلقة للمراجعة الإدارية (اعتماد/رفض مع تسجيل آمن).
class PayNoticesCard extends StatefulWidget {
  const PayNoticesCard({super.key});
  @override
  State<PayNoticesCard> createState() => _PayNoticesCardState();
}

class _PayNoticesCardState extends State<PayNoticesCard> {
  List items = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final j = await fetchWithFallback(
        context, Api.payNotices, 'GET', Api.u('/api/pay_notices.php'));
    if (!mounted) return;
    setState(() {
      loading = false;
      if (j != null && j['ok'] == true) {
        items = (j['pending'] as List?) ?? [];
      }
    });
  }

  Future<void> decide(int id, String decision) async {
    Map<String, dynamic>? j;
    try {
      j = await Api.payDecide(id, decision);
    } on FormatException catch (e) {
      if (e.message.contains('CHALLENGE_AES') && mounted) {
        final txt = await _loaderText(context, 'POST',
            Api.u('/api/pay_decide.php'), {
          'token': Api.token,
          'notice_id': id,
          'decision': decision,
        });
        if (txt != null) {
          try {
            j = jsonDecode(txt) as Map<String, dynamic>;
          } catch (_) {}
        }
      }
    } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(j != null && j['ok'] == true
            ? '${j['msg']}'
            : 'تعذر — ${j?['msg'] ?? 'حاول مجدداً'}')));
    await load();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Card(
          child: Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator())));
    }
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Expanded(
                        child: Text('💰 إشعارات دفع بانتظار المراجعة',
                            style:
                                TextStyle(fontWeight: FontWeight.bold))),
                    IconButton(
                        icon: const Icon(Icons.refresh),
                        onPressed: load),
                  ]),
                  if (items.isEmpty)
                    const Text('لا إشعارات معلقة.',
                        style:
                            TextStyle(color: Colors.grey)),
                  for (final n in items)
                    Container(
                        margin:
                            const EdgeInsets.only(top: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                            border: Border.all(
                                color: Colors.grey.shade300),
                            borderRadius:
                                BorderRadius.circular(12)),
                        child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              Text(
                                  '${(n as Map)['member_name']} (عضوية ${n['member_number']})',
                                  style: const TextStyle(
                                      fontWeight:
                                          FontWeight.bold)),
                              Text(
                                  '${n['kind_ar']} — ${n['amount']} د.ب${n['month'] != null && '${n['month']}'.isNotEmpty ? ' • ${n['month']}' : ''}${n['agreement_no'] != null ? ' • ${n['agreement_no']}' : ''}'),
                              if ('${n['method'] ?? ''}'
                                      .isNotEmpty ||
                                  '${n['ref'] ?? ''}'.isNotEmpty)
                                Text(
                                    '${n['method'] ?? ''} ${n['ref'] ?? ''}',
                                    style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey)),
                              const SizedBox(height: 6),
                              Row(children: [
                                Expanded(
                                    child: FilledButton(
                                        onPressed: () => decide(
                                            (n['id'] as num).toInt(),
                                            'approve'),
                                        child: const Text(
                                            'اعتماد وتسجيل'))),
                                const SizedBox(width: 8),
                                Expanded(
                                    child: OutlinedButton(
                                        onPressed: () => decide(
                                            (n['id'] as num).toInt(),
                                            'reject'),
                                        child:
                                            const Text('رفض'))),
                              ]),
                            ])),
                ])));
  }
}

/// تسجيل اشتراك مباشر لعضو (إداري).
class SubAddCard extends StatefulWidget {
  const SubAddCard({super.key});
  @override
  State<SubAddCard> createState() => _SubAddCardState();
}

class _SubAddCardState extends State<SubAddCard> {
  final numC = TextEditingController();
  final monC = TextEditingController();
  final amtC = TextEditingController(text: '5');
  String msg = '';

  Future<void> send() async {
    final m = int.tryParse(numC.text.trim()) ?? 0;
    final amt = double.tryParse(amtC.text.trim()) ?? 0;
    if (m <= 0 ||
        !RegExp(r'^\d{4}-\d{2}$').hasMatch(monC.text.trim()) ||
        amt <= 0) {
      setState(() => msg = 'أكمل: رقم عضو + شهر YYYY-MM + مبلغ.');
      return;
    }
    Map<String, dynamic>? j;
    try {
      j = await Api.subAdd(m, monC.text.trim(), amt);
    } on FormatException catch (e) {
      if (e.message.contains('CHALLENGE_AES') && mounted) {
        final txt = await _loaderText(context, 'POST',
            Api.u('/api/sub_add.php'), {
          'token': Api.token,
          'member_number': m,
          'month': monC.text.trim(),
          'amount': amt,
        });
        if (txt != null) {
          try {
            j = jsonDecode(txt) as Map<String, dynamic>;
          } catch (_) {}
        }
      }
    } catch (e) {
      setState(() => msg = 'تعذر التسجيل: $e');
      return;
    }
    if (!mounted) return;
    setState(() => msg = (j != null && j['ok'] == true)
        ? '✅ ${j['msg']}'
        : '❌ ${j?['msg'] ?? 'تعذر التسجيل'}');
  }

  @override
  Widget build(BuildContext context) {
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('➕ تسجيل اشتراك لعضو',
                      style:
                          TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                        child: TextField(
                            controller: numC,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'رقم العضو',
                                border: OutlineInputBorder()))),
                    const SizedBox(width: 8),
                    Expanded(
                        child: TextField(
                            controller: monC,
                            decoration: const InputDecoration(
                                labelText: 'الشهر YYYY-MM',
                                border: OutlineInputBorder()))),
                    const SizedBox(width: 8),
                    Expanded(
                        child: TextField(
                            controller: amtC,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'المبلغ',
                                border: OutlineInputBorder()))),
                  ]),
                  const SizedBox(height: 8),
                  FilledButton(
                      onPressed: send,
                      child: const Text('تسجيل الاشتراك')),
                  if (msg.isNotEmpty)
                    Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(msg)),
                ])));
  }
}

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  Map<String, dynamic>? data;
  String err = '';
  bool loading = true;
  final verCodeC = TextEditingController();
  final verNameC = TextEditingController();
  final verUrlC = TextEditingController();
  final verNotesC = TextEditingController();
  String verMsg = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      err = '';
    });
    final j = await fetchWithFallback(
        context, Api.adminOverview, 'GET', Api.u('/api/admin_overview.php'));
    if (!mounted) return;
    if (j == null) {
      setState(() {
        err = 'تعذر التحميل — حاول مجدداً.';
        loading = false;
      });
    } else if (j['ok'] == true) {
      setState(() {
        data = j;
        loading = false;
      });
    } else {
      setState(() {
        err = (j['msg'] ?? 'غير مصرح').toString();
        loading = false;
      });
    }
  }

  Future<void> _publishVersion() async {
    final code = int.tryParse(verCodeC.text.trim()) ?? 0;
    if (code <= 0 || verNameC.text.trim().isEmpty ||
        verUrlC.text.trim().isEmpty) {
      setState(() => verMsg = 'أكمل: الرقم + الاسم + رابط APK.');
      return;
    }
    setState(() => verMsg = 'جارٍ النشر…');
    final j = await fetchWithFallback(
        context,
        () => Api.appVersionSave(code, verNameC.text.trim(),
            verUrlC.text.trim(), verNotesC.text.trim()),
        'POST',
        Api.u('/api/app_version_save.php'),
        {
          'token': Api.token,
          'code': code,
          'name': verNameC.text.trim(),
          'url': verUrlC.text.trim(),
          'notes': verNotesC.text.trim(),
        });
    if (!mounted) return;
    setState(() => verMsg =
        (j != null && j['ok'] == true) ? '✅ ${j['msg']}' : 'تعذر النشر.');
  }

  Future<void> vote(Map l, String decision) async {
    final noteC = TextEditingController();
    final ok = await showDialog<bool>(
        context: context,
        builder: (d) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
                title: Text(decision == 'approve'
                    ? 'تأكيد الموافقة؟'
                    : 'تأكيد الرفض؟'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(
                      '${l['member_name']} — ${l['amount']} د.ب (${l['agreement_no']})'),
                  const SizedBox(height: 8),
                  TextField(
                      controller: noteC,
                      decoration: const InputDecoration(
                          labelText: 'ملاحظة (اختياري)',
                          border: OutlineInputBorder())),
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(d, false),
                      child: const Text('تراجع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(d, true),
                      child: Text(
                          decision == 'approve' ? 'اعتماد' : 'رفض')),
                ])));
    if (ok != true || !mounted) return;
    Map<String, dynamic>? j;
    try {
      j = await Api.loanVote(
          '${l['loan_id']}', decision, noteC.text.trim());
    } on FormatException catch (e) {
      if (e.message.contains('CHALLENGE_AES') && mounted) {
        final txt = await _loaderText(context, 'POST',
            Api.u('/api/loan_vote.php'), {
          'token': Api.token,
          'loan_id': '${l['loan_id']}',
          'decision': decision,
          'note': noteC.text.trim(),
        });
        if (txt != null) {
          try {
            j = jsonDecode(txt) as Map<String, dynamic>;
          } catch (_) {}
        }
      }
    } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(j != null && j['ok'] == true
            ? '${j['msg']}'
            : 'تعذر تسجيل الصوت — ${j?['msg'] ?? 'حاول مجدداً'}')));
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final counts = (data?['counts'] as Map?) ?? {};
    final pending = (data?['pending'] as List?) ?? [];
    final canLoans =
        ((data?['perms'] as Map?) ?? {})['can_manage_loans'] == 1;
    return Scaffold(
      appBar: AppBar(title: const Text('لوحة الإداري')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : err.isNotEmpty
              ? Center(child: Text(err))
              : RefreshIndicator(
                  onRefresh: load,
                  child: ListView(padding: const EdgeInsets.all(12), children: [
                    Row(children: [
                      _count('قيد المراجعة', '${counts['review'] ?? 0}',
                          Icons.pending_actions),
                      const SizedBox(width: 8),
                      _count('بانتظار كفيل',
                          '${counts['guarantor_pending'] ?? 0}', Icons.shield),
                      const SizedBox(width: 8),
                      _count('مساعدات مفتوحة',
                          '${counts['help_open'] ?? 0}', Icons.help_outline),
                    ]),
                    const SizedBox(height: 10),
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: [
                                  const Text('📢 نشر نسخة جديدة للتطبيق',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 8),
                                  Row(children: [
                                    Expanded(
                                        child: TextField(
                                            controller: verCodeC,
                                            keyboardType:
                                                TextInputType.number,
                                            decoration:
                                                const InputDecoration(
                                                    labelText:
                                                        'رقم النسخة (أكبر من السابقة)',
                                                    border:
                                                        OutlineInputBorder()))),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child: TextField(
                                            controller: verNameC,
                                            decoration:
                                                const InputDecoration(
                                                    labelText:
                                                        'الاسم (1.1.0)',
                                                    border:
                                                        OutlineInputBorder()))),
                                  ]),
                                  const SizedBox(height: 8),
                                  TextField(
                                      controller: verUrlC,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'رابط ملف APK المباشر',
                                          border: OutlineInputBorder())),
                                  const SizedBox(height: 8),
                                  TextField(
                                      controller: verNotesC,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'ملاحظات النسخة (اختياري)',
                                          border: OutlineInputBorder())),
                                  const SizedBox(height: 8),
                                  FilledButton(
                                      onPressed: _publishVersion,
                                      child: const Text(
                                          'نشر النسخة للأعضاء')),
                                  if (verMsg.isNotEmpty)
                                    Padding(
                                        padding:
                                            const EdgeInsets.only(top: 6),
                                        child: Text(verMsg)),
                                ]))),
                    const SizedBox(height: 10),
                    if (!canLoans)
                      const Card(
                          child: Padding(
                              padding: EdgeInsets.all(12),
                              child: Text(
                                  'لا تملك صلاحية إدارة القروض — تعرض العدادات فقط.'))),
                    const Text('طلبات بانتظار الاعتماد (3 من 5)',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    if (pending.isEmpty)
                      const Padding(
                          padding: EdgeInsets.all(8),
                          child: Text('لا توجد طلبات معلقة.')),
                    for (final l in pending)
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        '${(l as Map)['member_name']} (عضوية ${l['member_number']})',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold)),
                                    Text(
                                        '${l['amount']} د.ب على ${l['install_count']} شهر • ${l['agreement_no']}'),
                                    if ('${l['purpose'] ?? ''}'
                                        .isNotEmpty)
                                      Text('الغرض: ${l['purpose']}',
                                          style: const TextStyle(
                                              color: Colors.grey)),
                                    Text(
                                        'الأصوات: ✅ ${l['approved']}/3  ❌ ${l['rejected']}/3${l['my_vote'] != null ? ' • صوتّ: ${l['my_vote'] == 'approved' ? 'موافق' : 'رافض'}' : ''}',
                                        style: const TextStyle(
                                            fontSize: 12)),
                                    const SizedBox(height: 8),
                                    if (canLoans &&
                                        l['my_vote'] == null &&
                                        l['is_mine'] != true)
                                      Row(children: [
                                        Expanded(
                                            child: FilledButton(
                                                onPressed: () =>
                                                    vote(l, 'approve'),
                                                child: const Text(
                                                    'اعتماد'))),
                                        const SizedBox(width: 8),
                                        Expanded(
                                            child: OutlinedButton(
                                                onPressed: () =>
                                                    vote(l, 'reject'),
                                                child: const Text(
                                                    'رفض'))),
                                      ])
                                    else if (l['is_mine'] == true)
                                      const Text(
                                          'طلبك الخاص — لا يجوز التصويت عليه.',
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey))
                                    else if (l['my_vote'] != null)
                                      const Text('صوتت مسبقاً.',
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey)),
                                  ]))),
                    const PayNoticesCard(),
                    const SubAddCard(),
                  ])),
    );
  }

  Widget _count(String label, String n, IconData icon) {
    return Expanded(
        child: Card(
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(children: [
                  Icon(icon, color: Colors.blueGrey),
                  Text(n,
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                  Text(label,
                      style:
                          const TextStyle(fontSize: 11, color: Colors.grey),
                      textAlign: TextAlign.center),
                ]))));
  }
}

/// إشعار دفع: العضو يبلغ عن تحويل/سداد ليعتمده الإداري (اشتراك أو قسط).
class PayScreen extends StatefulWidget {
  const PayScreen({super.key});
  @override
  State<PayScreen> createState() => _PayScreenState();
}

class _PayScreenState extends State<PayScreen> {
  String kind = 'sub';
  final amtC = TextEditingController(text: '5');
  final monC = TextEditingController();
  final methodC = TextEditingController(text: 'تحويل');
  final refC = TextEditingController();
  List myLoans = [];
  String? loanId;
  List notices = [];
  String msg = '';
  String subHint = '';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    monC.text =
        '${now.year}-${now.month.toString().padLeft(2, '0')}';
    _refresh();
    _suggestMonth();
  }

  /// اقتراح أقدم شهر ناقص (مثل الترحيل التلقائي في الموقع).
  Future<void> _suggestMonth() async {
    try {
      final s = await Api.subscriptions();
      if (s['ok'] != true) return;
      final miss = (((s['last12'] as List?) ?? [])
              .where((m) => (m as Map)['status'] == 'missing')
              .map((m) => '${(m as Map)['month']}')
              .toList()
            ..sort());
      if (!mounted || miss.isEmpty) return;
      setState(() {
        monC.text = miss.first;
        subHint =
            'لديك شهور ناقصة (${miss.length}) — اقتُرح الأقدم: ${miss.first}';
      });
    } catch (_) {}
  }

  Future<void> _refresh() async {
    final j = await fetchWithFallback(
        context, Api.myNotices, 'GET', Api.u('/api/my_notices.php'));
    Map<String, dynamic>? lj;
    try {
      lj = await Api.myLoans();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      if (j != null && j['ok'] == true) {
        notices = (j['notices'] as List?) ?? [];
      }
      if (lj != null && lj['ok'] == true) {
        myLoans = ((lj['loans'] as List?) ?? [])
            .where((l) =>
                (l as Map)['status'] != 'done' &&
                (l as Map)['status'] != 'rejected')
            .toList();
      }
    });
  }

  Future<void> send() async {
    final amt = double.tryParse(amtC.text.trim()) ?? 0;
    if (amt <= 0) {
      setState(() => msg = 'أدخل مبلغاً صحيحاً.');
      return;
    }
    if (kind == 'sub' &&
        !RegExp(r'^\d{4}-\d{2}$').hasMatch(monC.text.trim())) {
      setState(() => msg = 'الشهر بصيغة YYYY-MM (مثال 2026-10).');
      return;
    }
    if (kind == 'loan' && (loanId == null || loanId!.isEmpty)) {
      setState(() => msg = 'اختر القرض أولاً.');
      return;
    }
    setState(() {
      busy = true;
      msg = '';
    });
    Map<String, dynamic>? j;
    try {
      j = await Api.payNotice(
          kind: kind,
          amount: amt,
          month: kind == 'sub' ? monC.text.trim() : '',
          loanId: kind == 'loan' ? loanId! : '',
          method: methodC.text.trim(),
          ref: refC.text.trim());
    } on FormatException catch (e) {
      if (e.message.contains('CHALLENGE_AES') && mounted) {
        final txt = await _loaderText(context, 'POST',
            Api.u('/api/pay_notice.php'), {
          'token': Api.token,
          'kind': kind,
          'amount': amt,
          'month': kind == 'sub' ? monC.text.trim() : '',
          'loan_id': kind == 'loan' ? loanId! : '',
          'method': methodC.text.trim(),
          'ref': refC.text.trim(),
        });
        if (txt != null) {
          try {
            j = jsonDecode(txt) as Map<String, dynamic>;
          } catch (_) {}
        }
      }
    } catch (e) {
      setState(() => msg = 'تعذر الإرسال: $e');
      setState(() => busy = false);
      return;
    }
    if (!mounted) return;
    setState(() => busy = false);
    if (j == null) {
      setState(() => msg = 'تعذر الإرسال — حاول مجدداً.');
    } else if (j!['ok'] == true) {
      setState(() => msg = '✅ ${j!['msg']}');
      await _refresh();
    } else {
      setState(() => msg = '❌ ${j!['msg'] ?? 'خطأ'}');
    }
  }

  Widget _noticeTile(Map n) {
    final st = '${n['status'] ?? ''}';
    final Color c =
        st == 'approved' ? Colors.green : st == 'rejected' ? Colors.red : Colors.orange;
    final IconData ic = st == 'approved'
        ? Icons.check_circle
        : st == 'rejected'
            ? Icons.cancel
            : Icons.pending;
    return Card(
      child: ListTile(
        leading: Icon(ic, color: c),
        title: Text('${n['kind_ar']} — ${n['amount']} د.ب'),
        subtitle: Text(_noticeSub(n)),
      ),
    );
  }

  String _noticeSub(Map n) {    final parts = <String>['${n['status_ar'] ?? ''}'];
    if ('${n['month'] ?? ''}'.isNotEmpty) {
      parts.add('${n['month']}');
    }
    if (n['agreement_no'] != null) {
      parts.add('${n['agreement_no']}');
    }
    return parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إشعار دفع')),
      body: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(padding: const EdgeInsets.all(12), children: [
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.stretch,
                        children: [
                          const Text('إشعار جديد',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold)),
                          Row(children: [
                            Expanded(
                                child: RadioListTile<String>(
                                    title: const Text('اشتراك'),
                                    value: 'sub',
                                    groupValue: kind,
                                    onChanged: (v) => setState(
                                        () => kind = v ?? 'sub'))),
                            Expanded(
                                child: RadioListTile<String>(
                                    title: const Text('قسط قرض'),
                                    value: 'loan',
                                    groupValue: kind,
                                    onChanged: (v) => setState(
                                        () => kind = v ?? 'loan'))),
                          ]),
                          if (kind == 'sub')
                            Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  TextField(
                                      controller: monC,
                                      decoration:
                                          const InputDecoration(
                                              labelText:
                                                  'الشهر (YYYY-MM)',
                                              border:
                                                  OutlineInputBorder())),
                                  if (subHint.isNotEmpty)
                                    Padding(
                                        padding: const EdgeInsets.only(
                                            top: 4),
                                        child: Text(subHint,
                                            style: const TextStyle(
                                                fontSize: 12,
                                                color: Colors.orange))),
                                ]),
                          if (kind == 'loan')
                            myLoans.isEmpty
                                ? const Text(
                                    'لا قرض قائم لديك.',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey))
                                : DropdownButtonFormField<String>(
                                    value: loanId,
                                    hint: const Text('اختر القرض'),
                                    items: myLoans
                                        .map((l) => DropdownMenuItem(
                                            value:
                                                '${(l as Map)['loan_id'] ?? ''}',
                                            child: Text(
                                                '${(l as Map)['agreement_no']} — المتبقي ${(l as Map)['remaining']}')))
                                        .toList(),
                                    onChanged: (v) =>
                                        setState(() => loanId = v),
                                    decoration: const InputDecoration(
                                        labelText: 'القرض',
                                        border:
                                            OutlineInputBorder())),
                          const SizedBox(height: 8),
                          TextField(
                              controller: amtC,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                  labelText: 'المبلغ (د.ب) شامل 5 اشتراك',
                                  border: OutlineInputBorder())),
                          const SizedBox(height: 8),
                          Row(children: [
                            Expanded(
                                child: TextField(
                                    controller: methodC,
                                    decoration: const InputDecoration(
                                        labelText: 'الطريقة (تحويل/بنفت/نقدي)',
                                        border: OutlineInputBorder()))),
                            const SizedBox(width: 8),
                            Expanded(
                                child: TextField(
                                    controller: refC,
                                    decoration: const InputDecoration(
                                        labelText: 'رقم المرجع (اختياري)',
                                        border: OutlineInputBorder()))),
                          ]),
                          const SizedBox(height: 8),
                          FilledButton(
                              onPressed: busy ? null : send,
                              child: Text(busy
                                  ? 'جارٍ الإرسال…'
                                  : 'إرسال الإشعار')),
                          if (msg.isNotEmpty)
                            Padding(
                                padding:
                                    const EdgeInsets.only(top: 8),
                                child: Text(msg)),
                        ]))),
            const SizedBox(height: 8),
            const Text('إشعاراتي السابقة',
                style: TextStyle(fontWeight: FontWeight.bold)),
            if (notices.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text('لا إشعارات بعد.')),
            for (final n in notices)
              _noticeTile(n),
          ])),
    );
  }
}

class LoanScreen extends StatefulWidget {
  final double maxLoan;
  final int maxInstall;
  const LoanScreen(
      {super.key, required this.maxLoan, required this.maxInstall});
  @override
  State<LoanScreen> createState() => _LoanScreenState();
}

class _LoanScreenState extends State<LoanScreen> {
  final amtC = TextEditingController(text: '80');
  final cntC = TextEditingController(text: '5');
  final gC = TextEditingController();
  String purpose = kLoanPurposes.first;
  String gName = '';
  String msg = '';
  bool busy = false;
  bool checkingG = false;

  double get _amt => double.tryParse(amtC.text.trim()) ?? 0;
  int get _cnt => int.tryParse(cntC.text.trim()) ?? 0;

  /// بطاقة الأهلية الحية: تمنع طلباً مرفوضاً حتماً قبل الإرسال.
  String? get _blockReason {
    if (_amt <= 0 || _cnt <= 0) return 'أدخل المبلغ وعدد الشهور.';
    if (_amt > widget.maxLoan) {
      return 'يتجاوز سقفك (${widget.maxLoan} د.ب).';
    }
    if (_cnt > widget.maxInstall) {
      return 'يتجاوز مدتك القصوى (${widget.maxInstall} شهر).';
    }
    if (_amt > 100 && gC.text.trim().isEmpty) return 'فوق 100 د.ب: أدخل رقم الضامن.';
    return null;
  }

  Future<void> _verifyGuarantor() async {
    final g = gC.text.trim();
    if (g.isEmpty) {
      setState(() => gName = '');
      return;
    }
    setState(() {
      checkingG = true;
      gName = '';
    });
    try {
      final j = await Api.guarantorCheck(g);
      if (!mounted) return;
      setState(() => gName = j['ok'] == true
          ? '✅ الضامن: ${j['name']}'
          : '❌ ${j['msg'] ?? 'رقم غير صالح'}');
    } on FormatException catch (e) {
      if (!e.message.contains('CHALLENGE_AES') || !mounted) {
        setState(() => gName = 'تعذر التحقق: $e');
        setState(() => checkingG = false);
        return;
      }
      final txt = await _loaderText(context, 'POST',
          Api.u('/api/guarantor_check.php'), {
        'token': Api.token,
        'g_member_number': g,
      });
      if (!mounted) return;
      if (txt == null) {
        setState(() => gName = 'تعذر التحقق — حاول مجدداً.');
      } else {
        try {
          final j = jsonDecode(txt) as Map<String, dynamic>;
          setState(() => gName = j['ok'] == true
              ? '✅ الضامن: ${j['name']}'
              : '❌ ${j['msg'] ?? 'رقم غير صالح'}');
        } catch (_) {
          setState(() => gName = 'تعذر التحقق.');
        }
      }
    } catch (e) {
      if (mounted) setState(() => gName = 'تعذر التحقق: $e');
    }
    if (mounted) setState(() => checkingG = false);
  }

  /// فتح الحاسبة وإرجاع النتيجة لتعبئة النموذج.
  Future<void> _fromCalc() async {
    final ret = await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => Directionality(
                textDirection: TextDirection.rtl,
                child: CalcScreen(
                    maxLoan: widget.maxLoan,
                    maxInstall: widget.maxInstall))));
    if (ret is Map && mounted) {
      final a = (ret['amount'] as num?)?.toDouble();
      final c = (ret['months'] as num?)?.toInt();
      if (a != null && c != null) {
        setState(() {
          amtC.text = a.toString();
          cntC.text = c.toString();
        });
      }
    }
  }

  Future<void> send() async {
    final block = _blockReason;
    if (block != null) {
      setState(() => msg = '⛔ $block');
      return;
    }
    setState(() {
      busy = true;
      msg = '';
    });
    try {
      final j = await Api.applyLoan(
          amount: _amt,
          count: _cnt,
          guarantor: gC.text.trim(),
          purpose: purpose);
      setState(() => msg = (j['ok'] == true)
          ? '✅ ${j['msg']} (${j['agreement_no']})'
          : '❌ ${j['msg']}');
    } on FormatException catch (e) {
      if (!e.message.contains('CHALLENGE_AES') || !mounted) {
        setState(() => msg = 'تعذر الإرسال: $e');
        setState(() => busy = false);
        return;
      }
      final payload = {
        'token': Api.token,
        'amount_num': _amt,
        'install_count': _cnt,
        if (gC.text.trim().isNotEmpty) 'g_member_number': gC.text.trim(),
        'g_relation': 'قريب',
        'loan_purpose': purpose,
      };
      final txt = await _loaderText(
          context, 'POST', Api.u('/api/loan_apply.php'), payload);
      if (!mounted) return;
      if (txt == null) {
        setState(() => msg = 'تعذر الإرسال — حاول مجدداً.');
      } else {
        try {
          final j = jsonDecode(txt) as Map<String, dynamic>;
          setState(() => msg = (j['ok'] == true)
              ? '✅ ${j['msg']} (${j['agreement_no']})'
              : '❌ ${j['msg']}');
        } catch (e2) {
          setState(() => msg = 'تعذر الإرسال: $e2');
        }
      }
    } catch (e) {
      setState(() => msg = 'تعذر الإرسال: $e');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final block = _blockReason;
    final base = _cnt > 0 ? ((_amt / _cnt) * 100).round() / 100 : 0;
    return Scaffold(
      appBar: AppBar(title: const Text('طلب قرض'), actions: [
        IconButton(
            icon: const Icon(Icons.calculate),
            tooltip: 'احسب أولاً',
            onPressed: _fromCalc),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                    'سقفك: ${widget.maxLoan} د.ب • حتى ${widget.maxInstall} شهر\nالقسط التقديري: $base + 5 اشتراك = ${base + 5} د.ب شهرياً',
                    style: const TextStyle(fontSize: 13)))),
        const SizedBox(height: 10),
        TextField(
            controller: amtC,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
                labelText: 'المبلغ (د.ب) — فوق 100 يحتاج ضامن',
                border: OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(
            controller: cntC,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
                labelText: 'عدد الأقساط (شهور)',
                border: OutlineInputBorder())),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
            value: purpose,
            items: kLoanPurposes
                .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                .toList(),
            onChanged: (v) => setState(() => purpose = v ?? purpose),
            decoration: const InputDecoration(
                labelText: 'الغرض من القرض',
                border: OutlineInputBorder())),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
              child: TextField(
                  controller: gC,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                      labelText: 'رقم الضامن (فقط لو فوق 100)',
                      border: OutlineInputBorder()))),
          const SizedBox(width: 8),
          FilledButton.tonal(
              onPressed: checkingG ? null : _verifyGuarantor,
              child: Text(checkingG ? '…' : 'تحقق')),
        ]),
        if (gName.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(gName,
                  style: TextStyle(
                      color: gName.startsWith('✅')
                          ? Colors.green
                          : Colors.red))),
        if (block != null)
          Card(
              color: Colors.red.shade50,
              margin: const EdgeInsets.only(top: 10),
              child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text('⛔ $block',
                      style: const TextStyle(color: Colors.red)))),
        const SizedBox(height: 12),
        SizedBox(
            width: double.infinity,
            child: FilledButton(
                onPressed: busy ? null : send,
                child: Text(busy ? 'جارٍ الإرسال…' : 'إرسال الطلب'))),
        if (msg.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(top: 10), child: Text(msg)),
        const SizedBox(height: 8),
        const Text('الطلب يظهر فوراً في لوحة الإدارة بالموقع.',
            style: TextStyle(fontSize: 12, color: Colors.grey)),
      ]),
    );
  }
}
