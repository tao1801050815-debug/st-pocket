import 'package:material_ui/material_ui.dart';
import 'screens/home_screen.dart';
import 'state/app_state.dart';
import 'theme/magic_theme.dart';
import 'widgets/liquid_glass.dart';
import 'widgets/magic_book_background.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const StPocketApp());
}

class StPocketApp extends StatefulWidget {
  const StPocketApp({super.key});

  @override
  State<StPocketApp> createState() => _StPocketAppState();
}

class _StPocketAppState extends State<StPocketApp> {
  final AppState _appState = AppState();

  @override
  void initState() {
    super.initState();
    _appState.init();
  }

  @override
  void dispose() {
    _appState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _appState,
      builder: (context, _) {
        final magic = _appState.magicTheme;
        final settings = _appState.settings;
        return MaterialApp(
          title: 'ST Pocket',
          debugShowCheckedModeBanner: false,
          theme: MagicThemes.buildThemeData(magic),
          builder: (context, child) {
            return LiquidGlassScope(
              enableBlur: settings.enableBlurEffects,
              child: MagicBookBackground(
                theme: magic,
                animate: settings.enableBackgroundAnimation,
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
          home: !_appState.initialized
              ? const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                )
              : HomeScreen(appState: _appState),
        );
      },
    );
  }
}
