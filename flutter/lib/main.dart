import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/local_store.dart';
import 'screens/chat_screen.dart';
import 'screens/lock_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/signup_screen.dart';
import 'state/app_state.dart';
import 'theme/bc_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
    DeviceOrientation.portraitUp,
  ]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Bc.bg,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  final AppState state = AppState(LocalStore());
  String? bootError;
  try {
    await state.load();
  } on Object catch (error) {
    bootError = error.toString();
  }

  runApp(BluechatApp(state: state, bootError: bootError));
}

class BluechatApp extends StatelessWidget {
  const BluechatApp({required this.state, super.key, this.bootError});

  final AppState state;
  final String? bootError;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bluechat',
      debugShowCheckedModeBanner: false,
      theme: Bc.theme(),
      builder: (BuildContext context, Widget? child) {
        return AnimatedBuilder(
          animation: state,
          builder: (BuildContext context, Widget? _) => _Root(
            state: state,
            bootError: bootError,
          ),
        );
      },
    );
  }
}

enum _Stage { onboarding, signup, code, chat, locked, backed }

class _Root extends StatefulWidget {
  const _Root({required this.state, this.bootError});

  final AppState state;
  final String? bootError;

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  late _Stage _stage;
  bool _decided = false;

  @override
  void initState() {
    super.initState();
    _stage = _initialStage();
    _decided = widget.state.hasProfile;
    widget.state.addListener(_onState);
  }

  @override
  void dispose() {
    widget.state.removeListener(_onState);
    super.dispose();
  }

  void _onState() {
    // Données effacées depuis les réglages : on revient à l'entrée.
    if (!widget.state.hasProfile &&
        _stage != _Stage.onboarding &&
        _stage != _Stage.signup) {
      setState(() => _stage = _Stage.onboarding);
    }
  }

  _Stage _initialStage() {
    if (!widget.state.hasProfile) return _Stage.onboarding;
    if (widget.state.hasCode) return _Stage.locked;
    return _Stage.chat;
  }

  @override
  Widget build(BuildContext context) {
    if (!_decided) {
      // L'état est arrivé après le premier rendu (démarrage lent du stockage).
      _decided = true;
      _stage = _initialStage();
    }

    final Widget screen = switch (_stage) {
      _Stage.onboarding => OnboardingScreen(
        onFinish: () => setState(() => _stage = _Stage.signup),
      ),
      _Stage.signup => SignupScreen(
        state: widget.state,
        onBack: () => setState(() => _stage = _Stage.onboarding),
        onDone: () => setState(() => _stage = _Stage.code),
      ),
      _Stage.code => CodeSetupScreen(
        state: widget.state,
        onDone: () => setState(() => _stage = _Stage.chat),
      ),
      _Stage.chat => ChatScreen(state: widget.state),
      _Stage.locked => LockScreen(
        state: widget.state,
        onUnlocked: () => setState(() => _stage = _Stage.chat),
        onWiped: () => setState(() => _stage = _Stage.onboarding),
      ),
      _Stage.backed => ChatScreen(state: widget.state),
    };

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: KeyedSubtree(key: ValueKey<_Stage>(_stage), child: screen),
    );
  }
}
