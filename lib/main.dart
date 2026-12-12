import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme/app_theme.dart';
import 'services/settings_service.dart';
import 'pages/main_shell.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Portrait + landscape both supported; lock status bar style
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));

  final prefs = await SharedPreferences.getInstance();
  final settings = SettingsService(prefs);

  runApp(KwilApp(settings: settings));
}

class KwilApp extends StatefulWidget {
  final SettingsService settings;
  const KwilApp({super.key, required this.settings});

  @override
  State<KwilApp> createState() => _KwilAppState();
}

class _KwilAppState extends State<KwilApp> {
  @override
  void initState() {
    super.initState();
    widget.settings.addListener(_onSettingsChanged);
  }

  @override
  void dispose() {
    widget.settings.removeListener(_onSettingsChanged);
    super.dispose();
  }

  void _onSettingsChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.getPalette(widget.settings.theme);

    return MaterialApp(
      title: 'Kwil',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.buildMaterialTheme(palette),
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: _ScaledTextScaler(media.textScaler, 1.1),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: MainShell(settings: widget.settings),
    );
  }
}

class _ScaledTextScaler extends TextScaler {
  const _ScaledTextScaler(this.platformScaler, this.factor);

  final TextScaler platformScaler;
  final double factor;

  @override
  double scale(double fontSize) => platformScaler.scale(fontSize * factor);

  @override
  double get textScaleFactor => platformScaler.textScaleFactor * factor;

  @override
  int compareTo(TextScaler other) => scale(14).compareTo(other.scale(14));
}
