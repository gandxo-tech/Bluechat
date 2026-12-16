import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/local_store.dart';
import 'data/models.dart';
import 'screens/conversations_screen.dart';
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

  final AppState state = AppState(LocalStore());
  String? bootError;
  try {
    await state.load();
  } on Object catch (error) {
    bootError = error.toString();
  }

  runApp(BluechatApp(state: state, bootError: bootError));
}

class BluechatApp extends StatefulWidget {
  const BluechatApp({required this.state, super.key, this.bootError});

  final AppState state;
  final String? bootError;

  @override
  State<BluechatApp> createState() => _BluechatAppState();
}

class _BluechatAppState extends State<BluechatApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.state.addListener(_onState);
  }

  @override
  void dispose() {
    widget.state.removeListener(_onState);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onState() {
    if (mounted) setState(() {});
  }

  @override
  void didChangePlatformBrightness() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // L'app passe au second plan : la veille native prend le relais du pont
    // Bluetooth. Au retour, l'app reprend et traite les messages en attente.
    if (state == AppLifecycleState.paused) {
      widget.state.appInBackground = true;
      widget.state.stopNearby();
    } else if (state == AppLifecycleState.resumed) {
      widget.state.appInBackground = false;
      widget.state.startNearby();
      widget.state.drainVeille();
      widget.state.purgeExpired();
    }
  }

  ThemeMode get _mode => switch (widget.state.themeMode) {
    BcThemeMode.light => ThemeMode.light,
    BcThemeMode.dark => ThemeMode.dark,
    BcThemeMode.system => ThemeMode.system,
  };

  Brightness get _brightness {
    if (widget.state.themeMode == BcThemeMode.light) return Brightness.light;
    if (widget.state.themeMode == BcThemeMode.dark) return Brightness.dark;
    return WidgetsBinding.instance.platformDispatcher.platformBrightness;
  }

  @override
  Widget build(BuildContext context) {
    final Brightness brightness = _brightness;
    Bc.apply(brightness);

    return MaterialApp(
      title: 'Bluechat',
      debugShowCheckedModeBanner: false,
      theme: Bc.theme(Brightness.light),
      darkTheme: Bc.theme(Brightness.dark),
      themeMode: _mode,
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData media = MediaQuery.of(context);
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: Bc.overlay(brightness),
          child: MediaQuery(
            data: media.copyWith(
              textScaler: TextScaler.linear(widget.state.textSize.factor),
            ),
            child: KeyedSubtree(
              key: ValueKey<String>(
                '${brightness.name}-${widget.state.textSize.name}',
              ),
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      },
      home: _Root(state: widget.state, bootError: widget.bootError),
    );
  }
}

enum _Stage { onboarding, signup, code, chat, locked }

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
    if (widget.bootError != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur de chargement : ${widget.bootError}')),
        );
      });
    }
  }

  @override
  void dispose() {
    widget.state.removeListener(_onState);
    super.dispose();
  }

  void _onState() {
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
      _decided = true;
      _stage = _initialStage();
    }

    final Widget screen = switch (_stage) {
      _Stage.onboarding => OnboardingScreen(
        state: widget.state,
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
      _Stage.chat => ConversationsScreen(state: widget.state),
      _Stage.locked => LockScreen(
        state: widget.state,
        onUnlocked: () => setState(() => _stage = _Stage.chat),
        onWiped: () => setState(() => _stage = _Stage.onboarding),
      ),
    };

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 160),
      child: KeyedSubtree(key: ValueKey<_Stage>(_stage), child: screen),
    );
  }
}
