import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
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

/// Generador ligero de efectos de sonido arcade en memoria (WAV).
class ArcadeSoundBank {
  bool muted = false;

  void _play(SystemSoundType type) {
    if (muted) return;
    SystemSound.play(type);
  }

  void playPickup() => _play(SystemSoundType.click);
  void playStar() => _play(SystemSoundType.click);
  void playShield() => _play(SystemSoundType.click);
  void playHit() => _play(SystemSoundType.alert);
  void playWin() => _play(SystemSoundType.click);

  void dispose() {}
}

class GravityApp extends StatelessWidget {
  const GravityApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF00E5FF),
            brightness: Brightness.dark,
            surface: const Color(0xFF0B101B),
          ),
          scaffoldBackgroundColor: const Color(0xFF070B12),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF0B101B),
            foregroundColor: Colors.white,
            elevation: 0,
          ),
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
  final soundBank = ArcadeSoundBank();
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
  ui.Image? backgroundImage;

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
          game.totalStarsCollected = prefs.getInt('total_stars') ?? 0;
          unlockedLevel = prefs.getInt('unlocked_level') ?? 1;
        });
      }
    } catch (_) {}
  }

  Future<void> _saveProgress() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('high_score', game.highScore);
      await prefs.setInt('total_stars', game.totalStarsCollected);
      if (game.currentLevel > unlockedLevel) {
        unlockedLevel = game.currentLevel;
        await prefs.setInt('unlocked_level', unlockedLevel);
      }
    } catch (_) {}
  }

  Future<void> _loadAvatars() async {
    playerAvatar =
        await _decodeAssetImage('assets/images/player.png', size: 128);
    enemyAvatar = await _decodeAssetImage('assets/images/enemy.png', size: 128);
    backgroundImage = await _decodeAssetImage('assets/images/background.png');
    if (mounted) setState(() {});
  }

  Future<ui.Image?> _decodeAssetImage(String path, {int? size}) async {
    try {
      final data = await rootBundle.load(path);
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(),
        targetWidth: size,
        targetHeight: size,
      );
      final frame = await codec.getNextFrame();
      return frame.image;
    } catch (_) {
      return null;
    }
  }

  void listenSensors() {
    accelSub = accelerometerEvents.listen((e) {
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

    gyroSub = gyroscopeEvents.listen((g) {
      if (!manual && game.running && !game.paused && foreground) {
        final angularSpeed = g.x.abs() + g.y.abs() + g.z.abs();
        if (angularSpeed > 6.5) {
          if (game.triggerGyroPulse()) {
            HapticFeedback.mediumImpact();
            soundBank.playShield();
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
    if (!foreground || !game.running || game.paused) return;

    final event = game.step(tilt, dt);
    if (event == 1) {
      HapticFeedback.selectionClick();
      soundBank.playPickup();
      _saveProgress();
    } else if (event == 3) {
      HapticFeedback.mediumImpact();
      soundBank.playStar();
      _saveProgress();
    } else if (event == 2) {
      HapticFeedback.mediumImpact();
      soundBank.playWin();
      if (game.currentLevel < GravityGame.maxLevels &&
          game.currentLevel + 1 > unlockedLevel) {
        unlockedLevel = game.currentLevel + 1;
      }
      _saveProgress();
    } else if (event == -1) {
      HapticFeedback.heavyImpact();
      soundBank.playHit();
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
    soundBank.dispose();
    super.dispose();
  }

  void start() {
    setState(() {
      if (game.paused) {
        game.paused = false;
        last = null;
        return;
      }
      if (game.lives == 0 || game.gameWon) {
        game.reset(game.size, level: 1);
      } else if (game.levelCompleted) {
        game.reset(game.size, level: game.currentLevel + 1, keepScore: true);
      }
      game.running = true;
      game.paused = false;
      last = null;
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
    final lowTime = game.levelTimeLeft <= 10.0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gravity Ball · Flutter'),
        actions: [
          if (game.running)
            IconButton(
              tooltip: game.paused ? 'Reanudar' : 'Pausar',
              onPressed: () {
                setState(() {
                  game.paused = !game.paused;
                  if (!game.paused) last = null;
                });
              },
              icon: Icon(game.paused ? Icons.play_arrow : Icons.pause),
            ),
          IconButton(
            tooltip: soundBank.muted ? 'Activar sonido' : 'Silenciar',
            onPressed: () => setState(() => soundBank.muted = !soundBank.muted),
            icon: Icon(soundBank.muted ? Icons.volume_off : Icons.volume_up),
          ),
          IconButton(
            tooltip: 'Calibrar sensor',
            onPressed: calibrateSensor,
            icon: const Icon(Icons.my_location),
          ),
          IconButton(
            tooltip: 'Escudo / Turbo (Giroscopio)',
            onPressed: () {
              if (game.triggerGyroPulse()) {
                HapticFeedback.mediumImpact();
                soundBank.playShield();
              }
            },
            icon: Icon(
              Icons.shield,
              color: game.isShieldActive
                  ? const Color(0xFFFFD166)
                  : (game.shieldCooldown == 0
                      ? const Color(0xFF00E5FF)
                      : Colors.grey),
            ),
          ),
          IconButton(
            tooltip: 'Reiniciar',
            onPressed: () =>
                setState(() => game.reset(game.size, level: game.currentLevel)),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // HUD Superior: Puntos, Nivel, Reloj y Vidas
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Text('Puntos: ${game.score}',
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.bold)),
                      if (game.comboCount > 1) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF00F5D4).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF00F5D4)),
                          ),
                          child: Text(
                            'x${game.comboCount.clamp(1, 5)}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF00F5D4),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: game.hasChaser
                          ? const Color(0xFFFF2A5F).withValues(alpha: 0.22)
                          : const Color(0xFF00E5FF).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: game.hasChaser
                            ? const Color(0xFFFF2A5F)
                            : const Color(0xFF00E5FF),
                      ),
                    ),
                    child: Text(
                      'Nv ${game.currentLevel}/10 (${game.targetsCollectedInLevel}/${game.targetsRequiredForLevel})',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                  Row(
                    children: [
                      Icon(
                        Icons.timer,
                        size: 16,
                        color:
                            lowTime ? const Color(0xFFFF2A5F) : Colors.white70,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        '${game.levelTimeLeft.ceil()}s',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color:
                              lowTime ? const Color(0xFFFF2A5F) : Colors.white,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text('Vidas: ${game.lives}',
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ],
              ),
            ),
            // Barra de energía de Giroscopio + Estrellas + Récord
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Icon(
                    Icons.bolt,
                    size: 16,
                    color: game.shieldCooldown == 0
                        ? const Color(0xFF00E5FF)
                        : Colors.grey,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: LinearProgressIndicator(
                      value: game.isShieldActive
                          ? (game.shieldTimer / 2.2)
                          : (1.0 - (game.shieldCooldown / 4.5)).clamp(0.0, 1.0),
                      color: game.isShieldActive
                          ? const Color(0xFFFFD166)
                          : const Color(0xFF00E5FF),
                      backgroundColor: Colors.white12,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Icon(Icons.star, size: 17, color: Color(0xFFFFD166)),
                  const SizedBox(width: 2),
                  Text(
                      '${game.starsCollectedInLevel}/${GravityGame.maxStarsPerLevel}',
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFFFD166))),
                  const SizedBox(width: 10),
                  Text('Récord: ${game.highScore}',
                      style:
                          const TextStyle(fontSize: 12, color: Colors.white70)),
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
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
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
                            bgImage: backgroundImage,
                          ),
                        ),
                        if (!game.running || game.paused)
                          Center(
                            child: Card(
                              color: const Color(0xFF0B101B)
                                  .withValues(alpha: 0.92),
                              margin: const EdgeInsets.all(20),
                              child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      game.paused
                                          ? 'Juego en Pausa'
                                          : game.gameWon
                                              ? '¡Campeón Galáctico!'
                                              : game.lives == 0
                                                  ? 'Juego terminado'
                                                  : game.levelCompleted
                                                      ? '¡Nivel ${game.currentLevel} Superado!'
                                                      : 'Gravity Ball',
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall,
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      game.currentLevelTitle,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFFFFD166),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      game.paused
                                          ? 'Tómate un respiro. Pulsa continuar cuando estés listo.'
                                          : game.gameWon
                                              ? 'Completaste los 10 niveles con ${game.score} pts y ${game.totalStarsCollected} ★.'
                                              : game.lives == 0
                                                  ? 'Puntaje final: ${game.score} | Estrellas: ${game.totalStarsCollected} ★'
                                                  : game.hasChaser
                                                      ? '¡CUIDADO! Un cazador te persigue. Sacude tu celular para ganar un Escudo y ser mas Rapido.'
                                                      : 'Mueve tu celular para recolectar todas las estrellas pero ten cuidado con los obstaculos.',
                                      textAlign: TextAlign.center,
                                    ),
                                    if (!game.paused) ...[
                                      const SizedBox(height: 12),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        alignment: WrapAlignment.center,
                                        children: List.generate(
                                            GravityGame.maxLevels, (idx) {
                                          final lvl = idx + 1;
                                          final isChaseLvl = lvl >= 6;
                                          return ChoiceChip(
                                            label: Text('$lvl'),
                                            selected: game.currentLevel == lvl,
                                            selectedColor: isChaseLvl
                                                ? const Color(0xFFFF2A5F)
                                                : const Color(0xFF00E5FF)
                                                    .withValues(alpha: 0.45),
                                            onSelected: (_) {
                                              setState(() {
                                                game.reset(game.size,
                                                    level: lvl);
                                              });
                                            },
                                          );
                                        }),
                                      ),
                                    ],
                                    const SizedBox(height: 14),
                                    FilledButton(
                                      onPressed: start,
                                      child: Text(
                                        game.paused
                                            ? 'Continuar partida'
                                            : game.lives == 0 || game.gameWon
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
  final ui.Image? bgImage;

  GamePainter(this.game, {this.playerImage, this.enemyImage, this.bgImage});

  void _drawNeonBar(Canvas canvas, Rect rect, Color baseColor) {
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(8));

    canvas.drawRRect(
      rrect.inflate(2.5),
      Paint()
        ..color = baseColor.withValues(alpha: 0.28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    canvas.drawRRect(
      rrect,
      Paint()..color = baseColor.withValues(alpha: 0.78),
    );

    canvas.drawRRect(
      rrect,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  void _drawStar(Canvas canvas, Offset center, double outerRadius) {
    canvas.drawCircle(
      center,
      outerRadius + 6,
      Paint()..color = const Color(0xFFFFD166).withValues(alpha: 0.25),
    );

    final path = Path();
    final innerRadius = outerRadius * 0.45;
    for (int i = 0; i < 10; i++) {
      final r = i.isEven ? outerRadius : innerRadius;
      final angle = -pi / 2 + (i * pi / 5);
      final pt = Offset(
        center.dx + cos(angle) * r,
        center.dy + sin(angle) * r,
      );
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();

    canvas.drawPath(path, Paint()..color = const Color(0xFFFFD166));
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );
  }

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
      canvas.drawImageRect(
          image, src, dst, Paint()..filterQuality = FilterQuality.high);
      canvas.restore();

      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6,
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

  void _drawBackground(Canvas canvas, Size size) {
    if (bgImage != null) {
      final imgW = bgImage!.width.toDouble();
      final imgH = bgImage!.height.toDouble();
      final scale = max(size.width / imgW, size.height / imgH);
      final dstW = imgW * scale;
      final dstH = imgH * scale;
      final dst = Rect.fromLTWH(
        (size.width - dstW) / 2,
        (size.height - dstH) / 2,
        dstW,
        dstH,
      );
      final src = Rect.fromLTWH(0, 0, imgW, imgH);
      canvas.drawImageRect(
          bgImage!, src, dst, Paint()..filterQuality = FilterQuality.medium);
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFF050811).withValues(alpha: 0.28),
      );
    } else {
      final rect = Offset.zero & size;
      const gradient = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xff070b14), Color(0xff0f1c38), Color(0xff18122b)],
      );
      canvas.drawRect(rect, Paint()..shader = gradient.createShader(rect));
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    _drawBackground(canvas, size);

    final grid = Paint()
      ..color = const Color(0xFF00E5FF).withValues(alpha: 0.04);
    for (double x = 0; x < size.width; x += 36) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 0; y < size.height; y += 36) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    for (final r in game.obstacles) {
      _drawNeonBar(canvas, r, const Color(0xFFFF2A5F));
    }

    for (final m in game.movingObstacles) {
      _drawNeonBar(canvas, m.rect, const Color(0xFFFF9100));
    }

    for (int i = 0; i < game.trail.length; i++) {
      final ratio = (i + 1) / game.trail.length;
      canvas.drawCircle(
        game.trail[i],
        game.radius * ratio * 0.65,
        Paint()
          ..color = (game.isShieldActive
                  ? const Color(0xFFFFD166)
                  : const Color(0xFF00E5FF))
              .withValues(alpha: ratio * 0.28),
      );
    }

    // Objetivo: Cian Atmósfera / Esmeralda Neón
    const targetColor = Color(0xFF00F5D4);
    canvas.drawCircle(
      game.target,
      game.targetRadius + 6,
      Paint()..color = targetColor.withValues(alpha: 0.24),
    );
    canvas.drawCircle(
      game.target,
      game.targetRadius,
      Paint()..color = targetColor,
    );
    canvas.drawCircle(
      game.target,
      game.targetRadius * 0.45,
      Paint()..color = Colors.white.withValues(alpha: 0.8),
    );

    // Estrella dorada de bonificación
    if (game.hasStar) {
      _drawStar(canvas, game.star, game.starRadius);
    }

    // Enemigo perseguidor (Niveles 6 a 10)
    if (game.hasChaser) {
      const chaserColor = Color(0xFFFF2A5F);
      canvas.drawCircle(
        game.chaser,
        game.chaserRadius + 6,
        Paint()..color = chaserColor.withValues(alpha: 0.32),
      );
      _drawCircularAvatar(
        canvas,
        game.chaser,
        game.chaserRadius,
        enemyImage,
        chaserColor,
        chaserColor,
      );
    }

    // Aura de escudo activo
    if (game.isShieldActive) {
      canvas.drawCircle(
        game.ball,
        game.radius + 7,
        Paint()
          ..color = const Color(0xFFFFD166).withValues(alpha: 0.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }

    // Jugador
    _drawCircularAvatar(
      canvas,
      game.ball,
      game.radius,
      playerImage,
      game.isShieldActive ? const Color(0xFFFFD166) : const Color(0xFF00E5FF),
      const Color(0xFF00E5FF),
    );

    // Partículas
    for (final p in game.particles) {
      canvas.drawCircle(
        p.position,
        3.5,
        Paint()
          ..color = p.color.withValues(alpha: (p.life / 0.75).clamp(0.0, 1.0)),
      );
    }

    // Textos flotantes (+20 x2!, +100 ★ ¡PELIGRO!, etc.)
    for (final ft in game.floatingTexts) {
      final alpha = (ft.life / 1.1).clamp(0.0, 1.0);
      final tp = TextPainter(
        text: TextSpan(
          text: ft.text,
          style: TextStyle(
            color: ft.color.withValues(alpha: alpha),
            fontSize: 13,
            fontWeight: FontWeight.bold,
            shadows: [
              Shadow(
                color: Colors.black.withValues(alpha: alpha * 0.9),
                blurRadius: 4,
              ),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(
          (ft.position.dx - tp.width / 2)
              .clamp(8.0, size.width - tp.width - 8.0),
          (ft.position.dy - tp.height / 2)
              .clamp(8.0, size.height - tp.height - 8.0),
        ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant GamePainter oldDelegate) => true;
}
