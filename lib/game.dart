import 'dart:math';
import 'package:flutter/widgets.dart';

class MovingObstacle {
  Rect rect;
  Offset velocity;
  MovingObstacle(this.rect, this.velocity);
}

class Particle {
  Offset position;
  Offset velocity;
  double life;
  Color color;
  Particle(this.position, this.velocity, this.life, this.color);
}

class FloatingText {
  Offset position;
  String text;
  Color color;
  double life;
  FloatingText(this.position, this.text, this.color, {this.life = 1.1});
}

class LevelDefinition {
  final int level;
  final String title;
  final int targetGoal;
  final double timeLimit;
  final bool hasChaser;
  final double chaserSpeed;
  final List<Rect> staticObstacles;
  final List<MovingObstacle> movingObstacles;

  const LevelDefinition({
    required this.level,
    required this.title,
    required this.targetGoal,
    this.timeLimit = 45.0,
    this.hasChaser = false,
    this.chaserSpeed = 0,
    this.staticObstacles = const [],
    this.movingObstacles = const [],
  });
}

/// Motor independiente del sensor y de la interfaz (10 Niveles + Persecución + 3 Estrellas + Combos + Tiempo).
class GravityGame {
  final Random random;
  GravityGame({Random? random}) : random = random ?? Random();

  Size size = Size.zero;
  Offset ball = Offset.zero;
  Offset velocity = Offset.zero;
  Offset target = Offset.zero;

  // Sistema de Estrellas de Riesgo (Máximo 3 por nivel)
  Offset star = Offset.zero;
  bool hasStar = true;
  int starsCollectedInLevel = 0;
  int totalStarsCollected = 0;
  static const int maxStarsPerLevel = 3;

  // Enemigo perseguidor (Niveles 6 a 10)
  Offset chaser = Offset.zero;
  bool hasChaser = false;
  double chaserSpeed = 0;

  // Escudo / Turbo activado por Giroscopio + Protección al aparecer
  double shieldTimer = 0.0;
  double shieldCooldown = 0.0;
  bool get isShieldActive => shieldTimer > 0;

  // Temporizador y Combos
  double levelTimeLeft = 45.0;
  double levelTimeMax = 45.0;
  int comboCount = 0;
  double comboTimer = 0.0;

  List<Rect> obstacles = [];
  List<MovingObstacle> movingObstacles = [];
  List<Offset> trail = [];
  List<Particle> particles = [];
  List<FloatingText> floatingTexts = [];

  int score = 0;
  int highScore = 0;
  int lives = 3;
  int currentLevel = 1;
  int targetsCollectedInLevel = 0;
  int targetsRequiredForLevel = 3;
  bool running = false;
  bool paused = false;
  bool levelCompleted = false;
  bool gameWon = false;

  double get radius => 16;
  double get targetRadius => 13;
  double get starRadius => 13;
  double get chaserRadius => 17;

  static const int maxLevels = 10;

  LevelDefinition _buildLevelConfig(int lvl, Size s) {
    final w = s.width;
    final h = s.height;
    switch (lvl) {
      case 1:
        return LevelDefinition(
          level: 1,
          title: 'Nivel 1 · Órbita Inicial',
          targetGoal: 3,
          timeLimit: 40,
          staticObstacles: [
            Rect.fromLTRB(w * .12, h * .28, w * .45, h * .33),
            Rect.fromLTRB(w * .55, h * .65, w * .88, h * .70),
            Rect.fromLTRB(w * .20, h * .82, w * .60, h * .87),
          ],
        );
      case 2:
        return LevelDefinition(
          level: 2,
          title: 'Nivel 2 · Pasillo Estrecho',
          targetGoal: 4,
          timeLimit: 42,
          staticObstacles: [
            Rect.fromLTRB(w * .10, h * .20, w * .72, h * .24),
            Rect.fromLTRB(w * .28, h * .37, w * .90, h * .41),
            Rect.fromLTRB(w * .10, h * .64, w * .72, h * .68),
            Rect.fromLTRB(w * .28, h * .84, w * .90, h * .88),
          ],
        );
      case 3:
        return LevelDefinition(
          level: 3,
          title: 'Nivel 3 · Barreras Móviles',
          targetGoal: 4,
          timeLimit: 45,
          staticObstacles: [
            Rect.fromLTRB(w * .15, h * .20, w * .42, h * .24),
            Rect.fromLTRB(w * .58, h * .76, w * .85, h * .80),
          ],
          movingObstacles: [
            MovingObstacle(Rect.fromLTWH(w * .10, h * .34, w * .28, 16),
                const Offset(110, 0)),
            MovingObstacle(Rect.fromLTWH(w * .60, h * .64, w * .28, 16),
                const Offset(-110, 0)),
          ],
        );
      case 4:
        return LevelDefinition(
          level: 4,
          title: 'Nivel 4 · Cruz Dinámica',
          targetGoal: 5,
          timeLimit: 48,
          staticObstacles: [
            Rect.fromLTRB(w * .15, h * .18, w * .22, h * .38),
            Rect.fromLTRB(w * .78, h * .62, w * .85, h * .82),
          ],
          movingObstacles: [
            MovingObstacle(Rect.fromLTWH(w * .20, h * .34, w * .25, 16),
                const Offset(140, 0)),
            MovingObstacle(Rect.fromLTWH(w * .50, h * .65, w * .25, 16),
                const Offset(-140, 0)),
          ],
        );
      case 5:
        return LevelDefinition(
          level: 5,
          title: 'Nivel 5 · Laberinto Crítico',
          targetGoal: 5,
          timeLimit: 50,
          staticObstacles: [
            Rect.fromLTRB(w * .10, h * .18, w * .42, h * .22),
            Rect.fromLTRB(w * .58, h * .18, w * .90, h * .22),
            Rect.fromLTRB(w * .10, h * .78, w * .42, h * .82),
            Rect.fromLTRB(w * .58, h * .78, w * .90, h * .82),
          ],
          movingObstacles: [
            MovingObstacle(Rect.fromLTWH(w * .30, h * .34, w * .30, 16),
                const Offset(160, 0)),
            MovingObstacle(Rect.fromLTWH(w * .40, h * .64, w * .30, 16),
                const Offset(-160, 0)),
          ],
        );
      case 6:
        return LevelDefinition(
          level: 6,
          title: 'Nivel 6 · ¡Persecución Lenta!',
          targetGoal: 4,
          timeLimit: 45,
          hasChaser: true,
          chaserSpeed: 68,
          staticObstacles: [
            Rect.fromLTRB(w * .20, h * .28, w * .80, h * .32),
            Rect.fromLTRB(w * .20, h * .68, w * .80, h * .72),
          ],
        );
      case 7:
        return LevelDefinition(
          level: 7,
          title: 'Nivel 7 · Cazador Ágil',
          targetGoal: 5,
          timeLimit: 48,
          hasChaser: true,
          chaserSpeed: 84,
          staticObstacles: [
            Rect.fromLTRB(w * .12, h * .22, w * .38, h * .26),
            Rect.fromLTRB(w * .62, h * .22, w * .88, h * .26),
            Rect.fromLTRB(w * .32, h * .76, w * .68, h * .80),
          ],
          movingObstacles: [
            MovingObstacle(Rect.fromLTWH(w * .15, h * .36, w * .26, 16),
                const Offset(130, 0)),
            MovingObstacle(Rect.fromLTWH(w * .58, h * .62, w * .26, 16),
                const Offset(-130, 0)),
          ],
        );
      case 8:
        return LevelDefinition(
          level: 8,
          title: 'Nivel 8 · Sin Escapatoria',
          targetGoal: 5,
          timeLimit: 50,
          hasChaser: true,
          chaserSpeed: 98,
          staticObstacles: [
            Rect.fromLTRB(w * .22, h * .18, w * .27, h * .38),
            Rect.fromLTRB(w * .73, h * .62, w * .78, h * .82),
          ],
          movingObstacles: [
            MovingObstacle(Rect.fromLTWH(w * .15, h * .34, w * .25, 16),
                const Offset(150, 0)),
            MovingObstacle(Rect.fromLTWH(w * .55, h * .65, w * .25, 16),
                const Offset(-150, 0)),
          ],
        );
      case 9:
        return LevelDefinition(
          level: 9,
          title: 'Nivel 9 · Asedio Total',
          targetGoal: 6,
          timeLimit: 55,
          hasChaser: true,
          chaserSpeed: 112,
          staticObstacles: [
            Rect.fromLTRB(w * .12, h * .20, w * .42, h * .24),
            Rect.fromLTRB(w * .58, h * .20, w * .88, h * .24),
            Rect.fromLTRB(w * .12, h * .76, w * .42, h * .80),
            Rect.fromLTRB(w * .58, h * .76, w * .88, h * .80),
          ],
          movingObstacles: [
            MovingObstacle(Rect.fromLTWH(w * .18, h * .35, w * .28, 16),
                const Offset(170, 0)),
            MovingObstacle(Rect.fromLTWH(w * .54, h * .63, w * .28, 16),
                const Offset(-170, 0)),
          ],
        );
      default:
        return LevelDefinition(
          level: 10,
          title: 'Nivel 10 · Duelo Final',
          targetGoal: 7,
          timeLimit: 60,
          hasChaser: true,
          chaserSpeed: 128,
          staticObstacles: [
            Rect.fromLTRB(w * .18, h * .22, w * .45, h * .26),
            Rect.fromLTRB(w * .55, h * .74, w * .82, h * .78),
          ],
          movingObstacles: [
            MovingObstacle(Rect.fromLTWH(w * .10, h * .36, w * .25, 16),
                const Offset(190, 0)),
            MovingObstacle(Rect.fromLTWH(w * .65, h * .62, w * .25, 16),
                const Offset(-190, 0)),
          ],
        );
    }
  }

  String get currentLevelTitle => _buildLevelConfig(currentLevel, size).title;

  void reset(Size s, {int level = 1, bool keepScore = false}) {
    size = s;
    if (!keepScore) {
      score = 0;
      lives = 3;
      totalStarsCollected = 0;
    }
    currentLevel = level.clamp(1, maxLevels);
    targetsCollectedInLevel = 0;
    starsCollectedInLevel = 0;
    comboCount = 0;
    comboTimer = 0.0;
    running = false;
    paused = false;
    levelCompleted = false;
    gameWon = false;
    shieldTimer = 0.0;
    shieldCooldown = 0.0;
    trail.clear();
    particles.clear();
    floatingTexts.clear();

    ball = Offset(s.width / 2, s.height / 2);
    velocity = Offset.zero;

    final cfg = _buildLevelConfig(currentLevel, s);
    targetsRequiredForLevel = cfg.targetGoal;
    levelTimeMax = cfg.timeLimit;
    levelTimeLeft = cfg.timeLimit;
    hasChaser = cfg.hasChaser;
    chaserSpeed = cfg.chaserSpeed;
    obstacles = List<Rect>.from(cfg.staticObstacles);
    movingObstacles = cfg.movingObstacles
        .map((m) => MovingObstacle(m.rect, m.velocity))
        .toList();

    chaser = Offset(s.width - 32, 32);

    relocate();
    relocateStar();
  }

  void addFloatingText(Offset pos, String text, Color color) {
    floatingTexts.add(FloatingText(pos, text, color));
  }

  bool triggerGyroPulse() {
    if (!running || paused || shieldCooldown > 0 || isShieldActive)
      return false;
    shieldTimer = 2.2;
    shieldCooldown = 4.5;
    _spawnParticles(ball, const Color(0xFF00E5FF), 18);
    addFloatingText(
        ball - const Offset(0, 24), '¡ESCUDO ACTIVO!', const Color(0xFF00E5FF));

    if (hasChaser) {
      final diff = chaser - ball;
      final dist = diff.distance;
      if (dist > 0 && dist < 180) {
        chaser += (diff / dist) * 90;
        chaser = Offset(
          chaser.dx.clamp(
              chaserRadius, max(chaserRadius, size.width - chaserRadius)),
          chaser.dy.clamp(
              chaserRadius, max(chaserRadius, size.height - chaserRadius)),
        );
      }
    }
    return true;
  }

  bool hits(Offset p, double r, Rect rect) {
    final nearest = Offset(
      p.dx.clamp(rect.left, rect.right).toDouble(),
      p.dy.clamp(rect.top, rect.bottom).toDouble(),
    );
    return (p - nearest).distance <= r;
  }

  Offset _findFreePoint(double itemRadius, {Offset? avoidPoint}) {
    for (int i = 0; i < 300; i++) {
      final p = Offset(
        26 + random.nextDouble() * max(0, size.width - 52),
        26 + random.nextDouble() * max(0, size.height - 52),
      );
      final hitsStatic = obstacles.any((r) => hits(p, itemRadius + 6, r));
      final hitsMoving =
          movingObstacles.any((m) => hits(p, itemRadius + 6, m.rect));
      final farFromBall = (p - ball).distance > radius + itemRadius + 18;
      final farFromOther = avoidPoint == null || (p - avoidPoint).distance > 36;
      if (farFromBall && farFromOther && !hitsStatic && !hitsMoving) {
        return p;
      }
    }
    return const Offset(28, 28);
  }

  void relocate() {
    target = _findFreePoint(targetRadius, avoidPoint: hasStar ? star : null);
  }

  void relocateStar() {
    if (starsCollectedInLevel >= maxStarsPerLevel) {
      hasStar = false;
      return;
    }
    hasStar = true;
    star = _findFreePoint(starRadius, avoidPoint: target);
  }

  void _spawnExtraMovingObstacle() {
    if (size.width < 80 || size.height < 80) return;
    final isHorizontal = random.nextBool();
    final obsW = isHorizontal ? size.width * 0.24 : 16.0;
    final obsH = isHorizontal ? 16.0 : size.height * 0.16;

    for (int i = 0; i < 100; i++) {
      final left = 16 + random.nextDouble() * max(1, size.width - obsW - 32);
      final top = 16 + random.nextDouble() * max(1, size.height - obsH - 32);
      final candidate = Rect.fromLTWH(left, top, obsW, obsH);

      if (!hits(ball, radius + 48, candidate) &&
          !hits(target, targetRadius + 14, candidate)) {
        final speed =
            (120 + random.nextDouble() * 65) * (random.nextBool() ? 1 : -1);
        final vel = isHorizontal ? Offset(speed, 0) : Offset(0, speed);
        movingObstacles.add(MovingObstacle(candidate, vel));
        _spawnParticles(candidate.center, const Color(0xFFFF9100), 14);
        return;
      }
    }
  }

  void _spawnParticles(Offset origin, Color color, int count) {
    for (int i = 0; i < count; i++) {
      final angle = random.nextDouble() * 2 * pi;
      final speed = 40 + random.nextDouble() * 140;
      particles.add(Particle(
        origin,
        Offset(cos(angle) * speed, sin(angle) * speed),
        0.45 + random.nextDouble() * 0.3,
        color,
      ));
    }
  }

  void _loseLife({String reason = '¡IMPACTO!'}) {
    lives--;
    comboCount = 0;
    comboTimer = 0.0;
    _spawnParticles(ball, const Color(0xFFFF2A5F), 22);
    addFloatingText(
        ball - const Offset(0, 20), reason, const Color(0xFFFF2A5F));
    ball = Offset(size.width / 2, size.height / 2);
    velocity = Offset.zero;
    shieldTimer = 1.2;
    trail.clear();
    if (hasChaser) {
      chaser = Offset(size.width - 32, 32);
    }
    if (lives <= 0) {
      lives = 0;
      running = false;
    }
  }

  /// Devuelve 1 al recoger objetivo, 2 al completar nivel, 3 al recoger estrella, -1 al chocar/tiempo, 0 en otro caso.
  int step(Offset tilt, double dt) {
    if (!running || paused || lives <= 0 || size.width < 40 || size.height < 40)
      return 0;

    // Actualizar temporizador del nivel
    levelTimeLeft = max(0.0, levelTimeLeft - dt);
    if (levelTimeLeft <= 0.0) {
      levelTimeLeft = levelTimeMax;
      _loseLife(reason: '¡TIEMPO AGOTADO!');
      return -1;
    }

    // Actualizar temporizador de combo y escudo
    if (comboTimer > 0) {
      comboTimer = max(0.0, comboTimer - dt);
      if (comboTimer == 0.0) comboCount = 0;
    }
    if (shieldTimer > 0) shieldTimer = max(0.0, shieldTimer - dt);
    if (shieldCooldown > 0) shieldCooldown = max(0.0, shieldCooldown - dt);

    // Actualizar partículas y textos flotantes
    for (int i = particles.length - 1; i >= 0; i--) {
      particles[i].position += particles[i].velocity * dt;
      particles[i].life -= dt;
      if (particles[i].life <= 0) particles.removeAt(i);
    }
    for (int i = floatingTexts.length - 1; i >= 0; i--) {
      floatingTexts[i].position += const Offset(0, -28) * dt;
      floatingTexts[i].life -= dt;
      if (floatingTexts[i].life <= 0) floatingTexts.removeAt(i);
    }

    for (final m in movingObstacles) {
      var nextRect = m.rect.shift(m.velocity * dt);
      if (nextRect.left < 8 || nextRect.right > size.width - 8) {
        m.velocity = Offset(-m.velocity.dx, m.velocity.dy);
        nextRect = m.rect.shift(m.velocity * dt);
      }
      if (nextRect.top < 8 || nextRect.bottom > size.height - 8) {
        m.velocity = Offset(m.velocity.dx, -m.velocity.dy);
        nextRect = m.rect.shift(m.velocity * dt);
      }
      m.rect = nextRect;
    }

    velocity = (velocity + tilt * (95 * dt)) * pow(.97, dt * 60).toDouble();
    final maxSpeed = isShieldActive ? 560.0 : 450.0;
    if (velocity.distance > maxSpeed) {
      velocity = velocity / velocity.distance * maxSpeed;
    }

    var p = ball + velocity * dt;
    if (p.dx < radius || p.dx > size.width - radius) {
      velocity = Offset(-velocity.dx * .65, velocity.dy);
    }
    if (p.dy < radius || p.dy > size.height - radius) {
      velocity = Offset(velocity.dx, -velocity.dy * .65);
    }
    ball = Offset(
      p.dx.clamp(radius, size.width - radius).toDouble(),
      p.dy.clamp(radius, size.height - radius).toDouble(),
    );

    trail.add(ball);
    if (trail.length > 14) trail.removeAt(0);

    // Enemigo cazador (Niveles 6 a 10)
    if (hasChaser) {
      final toPlayer = ball - chaser;
      final dist = toPlayer.distance;
      if (dist > 1) {
        final dir = isShieldActive ? -(toPlayer / dist) : (toPlayer / dist);
        final speed = isShieldActive ? chaserSpeed * 0.5 : chaserSpeed;
        chaser += dir * speed * dt;
        chaser = Offset(
          chaser.dx.clamp(chaserRadius, size.width - chaserRadius),
          chaser.dy.clamp(chaserRadius, size.height - chaserRadius),
        );
      }

      if (!isShieldActive &&
          (ball - chaser).distance <= radius + chaserRadius - 2) {
        _loseLife(reason: '¡ATRAPADO!');
        return -1;
      }
    }

    // Obstáculos
    if (!isShieldActive) {
      final hitStatic = obstacles.any((r) => hits(ball, radius, r));
      final hitMoving = movingObstacles.any((m) => hits(ball, radius, m.rect));
      if (hitStatic || hitMoving) {
        _loseLife(reason: '¡CHOQUE!');
        return -1;
      }
    }

    // Estrella Dorada (+100 pts, acelera al cazador y crea obstáculo móvil)
    if (hasStar && (ball - star).distance <= radius + starRadius) {
      starsCollectedInLevel++;
      totalStarsCollected++;
      score += 100;
      if (score > highScore) highScore = score;

      if (hasChaser) {
        chaserSpeed += 20.0;
      }
      _spawnExtraMovingObstacle();

      _spawnParticles(star, const Color(0xFFFFD166), 22);
      addFloatingText(
        star - const Offset(0, 16),
        hasChaser ? '+100 ★ ¡PELIGRO!' : '+100 ★ ¡OBSTÁCULO!',
        const Color(0xFFFFD166),
      );
      relocateStar();
      return 3;
    }

    // Objetivo verde con sistema de Combo
    if ((ball - target).distance <= radius + targetRadius) {
      comboCount++;
      comboTimer = 4.0;
      final multiplier = comboCount.clamp(1, 5);
      final gained = 10 * currentLevel * multiplier;
      score += gained;
      if (score > highScore) highScore = score;
      targetsCollectedInLevel++;

      _spawnParticles(target, const Color(0xFF00F5D4), 16);
      final label = multiplier > 1 ? '+$gained (x$multiplier!)' : '+$gained';
      addFloatingText(
          target - const Offset(0, 16), label, const Color(0xFF00F5D4));

      if (targetsCollectedInLevel >= targetsRequiredForLevel) {
        running = false;
        if (currentLevel >= maxLevels) {
          gameWon = true;
        } else {
          levelCompleted = true;
        }
        return 2;
      }

      relocate();
      return 1;
    }

    return 0;
  }
}
