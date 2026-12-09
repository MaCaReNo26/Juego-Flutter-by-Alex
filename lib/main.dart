import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'game.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const GravityApp());
}

class GravityApp extends StatelessWidget {
  const GravityApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorSchemeSeed: Colors.indigo,
          brightness: Brightness.dark,
          useMaterial3: true,
        ),
        home: const GamePage(),
      );
}

class GamePage extends StatefulWidget {
  const GamePage({super.key});
  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final game = GravityGame();
  late final Ticker ticker;

  StreamSubscription<AccelerometerEvent>? accelSub;
  StreamSubscription<GyroscopeEvent>? gyroSub;

  Offset rawAccel = Offset.zero;
  Offset calibrationOffset = Offset.zero;
  Offset tilt = Offset.zero;
  double tiltZ = 0;

  Duration? last;
  bool manual = false;
  bool sensorError = false;
  bool foreground = true;

  int unlockedLevel = 1;
  ui.Image? playerAvatar;
  ui.Image? enemyAvatar;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadProgress();
    _loadAvatars();
    ticker = createTicker(tick)..start();
    listenSensors();
  }

  Future<void> _loadProgress() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) {
        setState(() {
          game.highScore = prefs.getInt('high_score') ?? 0;
          unlockedLevel = prefs.getInt('unlocked_level') ?? 1;
        });
      }
    } catch (_) {}
  }

  Future<void> _saveProgress() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('high_score', game.highScore);
      if (game.currentLevel > unlockedLevel) {
        unlockedLevel = game.currentLevel;
        await prefs.setInt('unlocked_level', unlockedLevel);
      }
    } catch (_) {}
  }

  Future<void> _loadAvatars() async {
    playerAvatar = await _decodeAssetImage('assets/images/player.png');
    enemyAvatar = await _decodeAssetImage('assets/images/enemy.png');
    if (mounted) setState(() {});
  }

  Future<ui.Image?> _decodeAssetImage(String path) async {
    try {
      final data = await rootBundle.load(path);
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(),
        targetWidth: 128,
        targetHeight: 128,
      );
      final frame = await codec.getNextFrame();
      return frame.image;
    } catch (_) {
      return null; // Respaldo limpio si la imagen aún no está en assets
    }
  }

  void listenSensors() {
    // 1. Acelerómetro (Movimiento con calibración)
    accelSub = accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)
        .listen((e) {
      if (!manual) {
        rawAccel = Offset(-e.x, e.y);
        tilt = rawAccel - calibrationOffset;
        tiltZ = e.z;
      }
    }, onError: (Object e) {
      if (mounted) {
        setState(() {
          sensorError = true;
          manual = true;
          tilt = Offset.zero;
          tiltZ = 0;
        });
      }
    });

    // 2. Giroscopio (Giro rápido de muñeca = Escudo / Turbo)
    gyroSub = gyroscopeEventStream(samplingPeriod: SensorInterval.gameInterval)
        .listen((g) {
      if (!manual && game.running && foreground) {
        final angularSpeed = g.x.abs() + g.y.abs() + g.z.abs();
        if (angularSpeed > 6.5) {
          if (game.triggerGyroPulse()) {
            HapticFeedback.mediumImpact();
          }
        }
      }
    }, onError: (_) {});
  }

  void calibrateSensor() {
    setState(() {
      calibrationOffset = rawAccel;
      tilt = Offset.zero;
    });
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Sensor calibrado a la inclinación actual'),
        duration: Duration(seconds: 1),
      ),
    );
  }

  void tick(Duration now) {
    final dt = last == null
        ? 0.0
        : ((now - last!).inMicroseconds / 1000000).clamp(0.0, .035).toDouble();
    last = now;
    if (!foreground || !game.running) return;

    final event = game.step(tilt, dt);
    if (event == 1) {
      HapticFeedback.selectionClick();
      _saveProgress();
    } else if (event == 2) {
      HapticFeedback.mediumImpact();
      if (game.currentLevel < GravityGame.maxLevels &&
          game.currentLevel + 1 > unlockedLevel) {
        unlockedLevel = game.currentLevel + 1;
      }
      _saveProgress();
    } else if (event == -1) {
      HapticFeedback.heavyImpact();
      _saveProgress();
    }
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (kIsWeb && state == AppLifecycleState.inactive) return;

    foreground = state == AppLifecycleState.resumed;
    if (!foreground) {
      accelSub?.pause();
      gyroSub?.pause();
      tilt = Offset.zero;
      tiltZ = 0;
    } else {
      if (accelSub?.isPaused ?? false) accelSub?.resume();
      if (gyroSub?.isPaused ?? false) gyroSub?.resume();
      last = null;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    accelSub?.cancel();
    gyroSub?.cancel();
    ticker.dispose();
    super.dispose();
  }

  void start() {
    setState(() {
      if (game.lives == 0 || game.gameWon) {
        game.reset(game.size, level: 1);
      } else if (game.levelCompleted) {
        game.reset(game.size, level: game.currentLevel + 1, keepScore: true);
      }
      game.running = true;
    });
  }

  Widget direction(IconData icon, Offset value) => Listener(
        onPointerDown: (_) => tilt = value,
        onPointerUp: (_) => tilt = Offset.zero,
        onPointerCancel: (_) => tilt = Offset.zero,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon, size: 30),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gravity Ball · Flutter'),
        actions: [
          IconButton(
            tooltip: 'Calibrar sensor',
            onPressed: calibrateSensor,
            icon: const Icon(Icons.my_location),
          ),
          IconButton(
            tooltip: 'Escudo / Turbo (Giroscopio)',
            onPressed: () {
              if (game.triggerGyroPulse()) HapticFeedback.mediumImpact();
            },
            icon: Icon(
              Icons.shield,
              color: game.isShieldActive
                  ? Colors.cyanAccent
                  : (game.shieldCooldown == 0 ? Colors.amber : Colors.grey),
            ),
          ),
          IconButton(
            tooltip: 'Reiniciar',
            onPressed: () => setState(() => game.reset(game.size, level: game.currentLevel)),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // HUD Superior: Puntos, Nivel, Récord y Vidas
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Puntos: ${game.score}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: game.hasChaser
                          ? Colors.redAccent.withValues(alpha: 0.25)
                          : Colors.indigo.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: game.hasChaser ? Colors.redAccent : Colors.indigoAccent,
                      ),
                    ),
                    child: Text(
                      'Nv ${game.currentLevel}/10 (${game.targetsCollectedInLevel}/${game.targetsRequiredForLevel})',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                  Text('Vidas: ${game.lives}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            // Barra de energía de Giroscopio + Récord
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Icon(
                    Icons.bolt,
                    size: 16,
                    color: game.shieldCooldown == 0 ? Colors.cyanAccent : Colors.grey,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: LinearProgressIndicator(
                      value: game.isShieldActive
                          ? (game.shieldTimer / 2.2)
                          : (1.0 - (game.shieldCooldown / 4.5)).clamp(0.0, 1.0),
                      color: game.isShieldActive ? Colors.cyanAccent : Colors.amber,
                      backgroundColor: Colors.white12,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('Récord: ${game.highScore}',
                      style: const TextStyle(fontSize: 12, color: Colors.amber)),
                ],
              ),
            ),
            SwitchListTile(
              dense: true,
              title: Text(sensorError
                  ? 'Sensor no disponible · control manual'
                  : 'Control manual (emulador)'),
              value: manual,
              onChanged: (v) => setState(() {
                manual = v;
                tilt = Offset.zero;
                tiltZ = 0;
              }),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: LayoutBuilder(builder: (context, c) {
                  final s = Size(c.maxWidth, c.maxHeight);
                  if (s != game.size) {
                    game.reset(s, level: game.currentLevel);
                  }
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CustomPaint(
                          painter: GamePainter(
                            game,
                            playerImage: playerAvatar,
                            enemyImage: enemyAvatar,
                          ),
                        ),
                        if (!game.running)
                          Center(
                            child: Card(
                              margin: const EdgeInsets.all(20),
                              child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      game.gameWon
                                          ? '¡Campeón Galáctico!'
                                          : game.lives == 0
                                              ? 'Juego terminado'
                                              : game.levelCompleted
                                                  ? '¡Nivel ${game.currentLevel} Superado!'
                                                  : 'Gravity Ball',
                                      style: Theme.of(context).textTheme.headlineSmall,
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      game.currentLevelTitle,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.amber,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      game.gameWon
                                          ? 'Completaste los 10 niveles con ${game.score} pts.'
                                          : game.lives == 0
                                              ? 'Puntaje final: ${game.score}'
                                              : game.hasChaser
                                                  ? '¡CUIDADO! Un cazador te persigue. Agita el celular (giroscopio) para activar tu escudo.'
                                                  : 'Inclina el celular, recoge núcleos verdes y evita obstáculos rojos.',
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 12),
                                    // Selector rápido de niveles desbloqueados (1 a 10)
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      alignment: WrapAlignment.center,
                                      children: List.generate(GravityGame.maxLevels, (idx) {
                                        final lvl = idx + 1;
                                        final isChaseLvl = lvl >= 6;
                                        return ChoiceChip(
                                          label: Text('$lvl'),
                                          selected: game.currentLevel == lvl,
                                          selectedColor: isChaseLvl
                                              ? Colors.redAccent
                                              : Colors.indigoAccent,
                                          onSelected: (_) {
                                            setState(() {
                                              game.reset(game.size, level: lvl);
                                            });
                                          },
                                        );
                                      }),
                                    ),
                                    const SizedBox(height: 14),
                                    FilledButton(
                                      onPressed: start,
                                      child: Text(
                                        game.lives == 0 || game.gameWon
                                            ? 'Reiniciar'
                                            : game.levelCompleted
                                                ? 'Siguiente Nivel (${game.currentLevel + 1})'
                                                : 'Jugar / continuar',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                }),
              ),
            ),
            if (manual)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  direction(Icons.arrow_back, const Offset(-6, 0)),
                  direction(Icons.arrow_upward, const Offset(0, -6)),
                  direction(Icons.arrow_downward, const Offset(0, 6)),
                  direction(Icons.arrow_forward, const Offset(6, 0)),
                ],
              ),
            Padding(
              padding: const EdgeInsets.all(6),
              child: Text(
                'X: ${tilt.dx.toStringAsFixed(1)}   Y: ${tilt.dy.toStringAsFixed(1)}   Z: ${tiltZ.toStringAsFixed(1)} m/s²',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class GamePainter extends CustomPainter {
  final GravityGame game;
  final ui.Image? playerImage;
  final ui.Image? enemyImage;

  GamePainter(this.game, {this.playerImage, this.enemyImage});

  void _drawCircularAvatar(
    Canvas canvas,
    Offset center,
    double radius,
    ui.Image? image,
    Color borderColor,
    Color fallbackColor,
  ) {
    if (image != null) {
      canvas.save();
      final clipPath = Path()
        ..addOval(Rect.fromCircle(center: center, radius: radius));
      canvas.clipPath(clipPath);
      final src = Rect.fromLTWH(
        0,
        0,
        image.width.toDouble(),
        image.height.toDouble(),
      );
      final dst = Rect.fromCircle(center: center, radius: radius);
      canvas.drawImageRect(image, src, dst, Paint()..filterQuality = FilterQuality.high);
      canvas.restore();

      // Borde luminoso alrededor de la foto
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    } else {
      canvas.drawCircle(center, radius, Paint()..color = fallbackColor);
      canvas.drawCircle(
        center - Offset(radius * 0.28, radius * 0.28),
        radius * 0.28,
        Paint()..color = Colors.white70,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Fondo espacial oscuro
    canvas.drawColor(const Color(0xff0f172a), BlendMode.src);

    final grid = Paint()..color = const Color(0xff1e293b);
    for (double x = 0; x < size.width; x += 32) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 0; y < size.height; y += 32) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    // Obstáculos estáticos
    for (final r in game.obstacles) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(6)),
        Paint()..color = Colors.redAccent,
      );
    }

    // Obstáculos móviles
    for (final m in game.movingObstacles) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(m.rect, const Radius.circular(6)),
        Paint()..color = Colors.orangeAccent,
      );
    }

    // Estela de movimiento de la bolita
    for (int i = 0; i < game.trail.length; i++) {
      final ratio = (i + 1) / game.trail.length;
      canvas.drawCircle(
        game.trail[i],
        game.radius * ratio * 0.7,
        Paint()
          ..color = (game.isShieldActive ? Colors.cyanAccent : Colors.deepOrange)
              .withValues(alpha: ratio * 0.25),
      );
    }

    // Objetivo verde con halo
    canvas.drawCircle(
      game.target,
      game.targetRadius + 4,
      Paint()..color = Colors.greenAccent.withValues(alpha: 0.25),
    );
    canvas.drawCircle(
      game.target,
      game.targetRadius,
      Paint()..color = Colors.greenAccent,
    );

    // Enemigo perseguidor (Niveles 6 a 10)
    if (game.hasChaser) {
      canvas.drawCircle(
        game.chaser,
        game.chaserRadius + 5,
        Paint()..color = Colors.purpleAccent.withValues(alpha: 0.3),
      );
      _drawCircularAvatar(
        canvas,
        game.chaser,
        game.chaserRadius,
        enemyImage,
        Colors.purpleAccent,
        Colors.purple,
      );
    }

    // Aura de escudo activo (Giroscopio)
    if (game.isShieldActive) {
      canvas.drawCircle(
        game.ball,
        game.radius + 7,
        Paint()
          ..color = Colors.cyanAccent.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }

    // Jugador (con tu imagen si está en assets/images/player.png)
    _drawCircularAvatar(
      canvas,
      game.ball,
      game.radius,
      playerImage,
      game.isShieldActive ? Colors.cyanAccent : Colors.amber,
      Colors.deepOrange,
    );

    // Partículas de explosión
    for (final p in game.particles) {
      canvas.drawCircle(
        p.position,
        3.5,
        Paint()..color = p.color.withValues(alpha: (p.life / 0.75).clamp(0.0, 1.0)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant GamePainter oldDelegate) => true;
}