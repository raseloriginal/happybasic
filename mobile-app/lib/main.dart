import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'auth/login_page.dart';
import 'core/api.dart';
import 'core/offline.dart';
import 'core/push.dart';
import 'core/realtime.dart';
import 'core/session.dart';
import 'core/voice.dart';
import 'core/store.dart';
import 'dsr/dsr_home.dart';
import 'partner/partner_home.dart';
import 'retailer/retailer_home.dart';
import 'sr/sr_home.dart';
import 'ui/common.dart';
import 'ui/update.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // A bug in one screen must never show a red error page to a field user.
  ErrorWidget.builder = (details) => const Material(
        child: Center(child: Padding(padding: EdgeInsets.all(24), child: Text('কিছু একটা সমস্যা হয়েছে। পেছনে গিয়ে আবার চেষ্টা করুন।', textAlign: TextAlign.center))),
      );
  await LocalStore.init();
  await ApiClient.init();
  await PushService.initLocal();
  await OfflineQueue.instance.init();
  final auth = AuthState();
  await auth.init();
  runApp(ChangeNotifierProvider.value(value: auth, child: const HappyApp()));
}

class HappyApp extends StatelessWidget {
  const HappyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Happy',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(role: context.select<AuthState, String?>((a) => a.signedIn ? a.role : null)),
      // Without these delegates Flutter has no Bengali MaterialLocalizations and TextField / dialogs / date pickers crash.
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      locale: const Locale('bn', 'BD'),
      supportedLocales: const [Locale('bn', 'BD'), Locale('en')],
      home: const RoleGate(),
      builder: (context, child) => Stack(
        textDirection: TextDirection.ltr,
        children: [if (child != null) child, const VoiceBanner()],
      ),
    );
  }
}

/// Red strip shown while an admin is live-listening on the mic (Instant Talk). The worker always sees it —
/// the mic is never opened silently.
class VoiceBanner extends StatelessWidget {
  const VoiceBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding.top;
    return ListenableBuilder(
      listenable: Voice.instance,
      builder: (context, _) {
        if (!Voice.instance.listening) return const SizedBox.shrink();
        return Positioned(
          top: 0, left: 0, right: 0,
          child: Material(
            color: const Color(0xFFDC2626),
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, pad + 6, 16, 8),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: const [
                Icon(Icons.mic, color: Colors.white, size: 18),
                SizedBox(width: 8),
                Text('অ্যাডমিন লাইভ শুনছে · মাইক চালু আছে', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// One login, four apps: the role stored on the account picks the panel.
class RoleGate extends StatefulWidget {
  const RoleGate({super.key});
  @override
  State<RoleGate> createState() => _RoleGateState();
}

class _RoleGateState extends State<RoleGate> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back from the background: send what is waiting, reconnect the live link, refresh screens.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && context.read<AuthState>().signedIn) {
      Realtime.instance.resumed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    if (!auth.ready) {
      return Scaffold(backgroundColor: const Color(0xFF1057DF), body: Center(child: Image.asset('assets/images/logo.png', width: 130)));
    }
    if (auth.updateMessage != null) return UpdateRequiredPage(message: auth.updateMessage!);
    if (!auth.signedIn) return const LoginPage();
    return switch (auth.role) {
      'sr' => const SrHome(),
      'dsr' => const DsrHome(),
      'retailer' => const RetailerHome(),
      'partner' => const PartnerHome(),
      _ => const LoginPage(),
    };
  }
}
