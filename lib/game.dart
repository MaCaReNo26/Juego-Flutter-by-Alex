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

class LevelDefinition {
  final int level;
  final String title;
  final int targetGoal;
  final bool hasChaser;
  final double chaserSpeed;
  final List<Rect> staticObstacles;
  final List<MovingObstacle> movingObstacles;

  const LevelDefinition({
    required this.level,
    required this.title,
    required this.targetGoal,
    this.hasChaser = false,
    this.chaserSpeed = 0,
    this.staticObstacles = const [],
    this.movingObstacles = const [],
  });
}

/// Motor independiente del sensor y de la interfaz (10 Niveles + Persecución + Escudo).
class GravityGame {
  final Random random;
  GravityGame({Random? random}) : random = random ?? Random();

  Size size = Size.zero;
  Offset ball = Offset.zero;
  Offset velocity = Offset.zero;
  Offset target = Offset.zero;

  // Enemigo perseguidor (Niveles 6 a 10)
  Offset chaser = Offset.zero;
  bool hasChaser = false;
  double chaserSpeed = 0;

  // Escudo / Turbo activado por Giroscopio
  double shieldTimer = 0.0;
  double shieldCooldown = 0.0;
  bool get isShieldActive => shieldTimer > 0;

  List<Rect> obstacles = [];
  List<MovingObstacle> movingObstacles = [];
  List<Offset> trail = [];
  List<Particle> particles = [];

  int score = 0;
  int highScore = 0;
  int lives = 3;
  int currentLevel = 1;
  int targetsCollectedInLevel = 0;
  int targetsRequiredForLevel = 3;
  bool running = false;
  bool levelCompleted = false;
  bool gameWon = false;

  double get radius => 16;
  double get targetRadius => 13;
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
          staticObstacles: [
            Rect.fromLTRB(w * .12, h * .30, w * .45, h * .35),
            Rect.fromLTRB(w * .55, h * .60, w * .88, h * .65),
            Rect.fromLTRB(w * .20, h * .78, w * .60, h * .83),
          ],
        );
      case 2:
        return LevelDefinition(
          level: 2,
          title: 'Nivel 2 · Pasillo Estrecho',
          targetGoal: 4,
          staticObstacles: [
            Rect.fromLTRB(w * .10, h * .22, w * .72, h * .26),
            Rect.fromLTRB(w * .28, h * .45, w * .90, h * .49),
            Rect.fromLTRB(w * .10, h * .68, w * .72, h * .72),
            Rect.fromLTRB(w * .28, h * .86, w * .90, h * .90),
          ],
        );
      case 3:
        return LevelDefinition(
          level: 3,
          title: 'Nivel 3 · Barreras Móviles',
          targetGoal: 4,
          staticObstacles: [
            Rect.fromLTRB(w * .35, h * .48, w * .65, h * .52),
          ],
          movingObstacles: [
            MovingObstacle(Rect.fromLTWH(w * .10, h * .25, w * .28, 16), const Offset(110, 0)),
            MovingObstacle(Rect.fromLTWH(w * .60, h * .72, w * .28, 16), const Offset(-110, 0)),
          ],
        );
      case 4:
        return LevelDefinition(
          level: 4,
          title: 'Nivel 4 · Cruz Giratoria',
          targetGoal: 5,
          staticObstacles: [
            Rect.fromLTRB(w * .15, h * .20, w * .22, h * .42),
            Rect.fromLTRB(w * .78, h * .58, w * .85, h * .80),
          ],
          movingObstacles: [
            MovingObstacle(Rect.fromLTWH(w * .20, h * .35, w * .25, 16), const Offset(140, 0)),
            MovingObstacle(Rect.fromLTWH(w * .50, h * .65, w * .25, 16), const Offset(-140, 0)),
          ],
        );
      case 5:
        return LevelDefinition(
          level: 5,
          title: 'Nivel 5 · Laberinto Crítico',
          targetGoal: 5,
          staticObstacles: [
            Rect.fromLTRB(w * .10, h * .18, w * .42, h * .22),
            Rect.fromLTRB(w * .58, h * .18, w * .90, h * .22),
            Rect.fromLTRB(w * .10, h * .78, w * .42, h * .82),
            Rect.fromLTRB(w * .58, h * .78, w * .90, h * .82),
          ],
          movingObstacles: [
            MovingObstacle(Rect.fromLTWH(w * .30, h * .36, w * .30, 16), const Offset(160, 0)),
            MovingObstacle(Rect.fromLTWH(w * .40, h * .62, w * .30, 16), const Offset(-160, 0)),
          ],
        );
      // --- NIVELES 6 AL 10: CON BOLITA PERSEGUIDORA ---
      case 6:
        return LevelDefinition(
          level: 6,
          title: 'Nivel 6 · ¡Persecución Lenta!',
          targetGoal: 4,
          hasChaser: true,
          chaserSpeed: 68,
          staticObstacles: [
            Rect.fromLTRB(w * .20, h * .30, w * .80, h * .34),
            Rect.fromLTRB(w * .20, h * .66, w * .80, h * .70),
          ],
        );
      case 7:
        return LevelDefinition(
          level: 7,
          title: 'Nivel 7 · Cazador Ágil',
          targetGoal: 5,
          hasChaser: true,
          chaserSpeed: 84,
          staticObstacles: [
            Rect.fromLTRB(w * .15, h * .25, w * .40, h * .29),
            Rect.fromLTRB(w * .60, h * .25, w * .85, h * .29),
            Rect.fromLTRB(w * .35, h * .72, w * .65, h * .76),
          ],
          movingObstacles: [
            MovingObstacle(Rect.fromLTWH(w * .25, h * .48, w * .26, 16), const Offset(130, 0)),
          ],
        );
      case 8:
        return LevelDefinition(
          level: 8,
          title: 'Nivel 8 · Sin Escapatoria',
          targetGoal: 5,
          hasChaser: true,
          chaserSpeed: 98,
          staticObstacles: [
            Rect.fromLTRB(w * .22, h * .22, w * .27, h * .44),
            Rect.fromLTRB(w * .73, h * .56, w * .78, h * .78),
          ],
          movingObstacles: [
            MovingObstacle(Rect.fromLTWH(w * .15, h * .35, w * .25, 16), const Offset(150, 0)),
            MovingObstacle(Rect.fromLTWH(w * .55, h * .65, w * .25, 16), const Offset(-150, 0)),
          ],
        );
      case 9:
        return LevelDefinition(
          level: 9,
          title: 'Nivel 9 · Asedio Total',
          targetGoal: 6,
          hasChaser: true,
          chaserSpeed: 112,
          staticObstacles: [
            Rect.fromLTRB(w * .12, h * .20, w * .42, h * .24),
            Rect.fromLTRB(w * .58, h * .20, w * .88, h * .24),
            Rect.fromLTRB(w * .12, h * .76, w * .42, h * .80),
            Rect.fromLTRB(w * .58, h * .76, w * .88, h * .80),
          ],
          movingObstacles: [
            MovingObstacle(Rect.fromLTWH(w * .30, h * .48, w * .30, 16), const Offset(175, 0)),
          ],
        );
      default: // Nivel 10
        return LevelDefinition(
          level: 10,
          title: 'Nivel 10 · Duelo Final',
          targetGoal: 7,
          hasChaser: true,
          chaserSpeed: 128,
          staticObstacles: [
            Rect.fromLTRB(w * .18, h * .28, w * .45, h * .32),
            Rect.fromLTRB(w * .55, h * .68, w * .82, h * .72),
          ],
          movingObstacles: [
            MovingObstacle(Rect.fromLTWH(w * .10, h * .48, w * .25, 16), const Offset(190, 0)),
            MovingObstacle(Rect.fromLTWH(w * .65, h * .48, w * .25, 16), const Offset(-190, 0)),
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
    }
    currentLevel = level.clamp(1, maxLevels);
    targetsCollectedInLevel = 0;
    running = false;
    levelCompleted = false;
    gameWon = false;
    shieldTimer = 0.0;
    shieldCooldown = 0.0;
    trail.clear();
    particles.clear();

    ball = Offset(s.width / 2, s.height / 2);
    velocity = Offset.zero;

    final cfg = _buildLevelConfig(currentLevel, s);
    targetsRequiredForLevel = cfg.targetGoal;
    hasChaser = cfg.hasChaser;
    chaserSpeed = cfg.chaserSpeed;
    obstacles = List<Rect>.from(cfg.staticObstacles);
    movingObstacles = cfg.movingObstacles
        .map((m) => MovingObstacle(m.rect, m.velocity))
        .toList();

    // Ubicar al cazador en una esquina lejana al jugador
    chaser = Offset(s.width - 32, 32);

    relocate();
  }

  /// Activa el pulso de escudo/turbo mediante el giroscopio.
  bool triggerGyroPulse() {
    if (!running || shieldCooldown > 0 || isShieldActive) return false;
    shieldTimer = 2.2; // 2.2 segundos de invulnerabilidad y repulsión
    shieldCooldown = 4.5; // 4.5 segundos de recarga
    _spawnParticles(ball, const Color(0xFF00E5FF), 18);

    // Empujar lejos al cazador si está cerca
    if (hasChaser) {
      final diff = chaser - ball;
      final dist = diff.distance;
      if (dist > 0 && dist < 180) {
        chaser += (diff / dist) * 90;
        chaser = Offset(
          chaser.dx.clamp(chaserRadius, max(chaserRadius, size.width - chaserRadius)),
          chaser.dy.clamp(chaserRadius, max(chaserRadius, size.height - chaserRadius)),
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

  void relocate() {
    for (int i = 0; i < 300; i++) {
      final p = Offset(
        24 + random.nextDouble() * max(0, size.width - 48),
        24 + random.nextDouble() * max(0, size.height - 48),
      );
      final hitsStatic = obstacles.any((r) => hits(p, targetRadius + 6, r));
      final hitsMoving = movingObstacles.any((m) => hits(p, targetRadius + 6, m.rect));
      if ((p - ball).distance > radius + targetRadius + 16 && !hitsStatic && !hitsMoving) {
        target = p;
        return;
      }
    }
    target = const Offset(24, 24);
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

  void _loseLife() {
    lives--;
    _spawnParticles(ball, const Color(0xFFFF1744), 22);
    ball = Offset(size.width / 2, size.height / 2);
    velocity = Offset.zero;
    trail.clear();
    if (hasChaser) {
      chaser = Offset(size.width - 32, 32);
    }
    if (lives <= 0) {
      lives = 0;
      running = false;
    }
  }

  /// Devuelve 1 al recoger objetivo, 2 al completar nivel, -1 al chocar/morir, 0 en otro caso.
  int step(Offset tilt, double dt) {
    if (!running || lives <= 0 || size.width < 40 || size.height < 40) return 0;

    // Actualizar temporizadores del escudo
    if (shieldTimer > 0) shieldTimer = max(0.0, shieldTimer - dt);
    if (shieldCooldown > 0) shieldCooldown = max(0.0, shieldCooldown - dt);

    // Actualizar partículas
    for (int i = particles.length - 1; i >= 0; i--) {
      particles[i].position += particles[i].velocity * dt;
      particles[i].life -= dt;
      if (particles[i].life <= 0) particles.removeAt(i);
    }

    // Mover obstáculos dinámicos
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

    // Física de la esfera principal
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

    // Estela de movimiento
    trail.add(ball);
    if (trail.length > 14) trail.removeAt(0);

    // Lógica del Enemigo Cazador (Niveles 6 a 10)
    if (hasChaser) {
      final toPlayer = ball - chaser;
      final dist = toPlayer.distance;
      if (dist > 1) {
        // Si el escudo está activo, el cazador huye ligeramente
        final dir = isShieldActive ? -(toPlayer / dist) : (toPlayer / dist);
        final speed = isShieldActive ? chaserSpeed * 0.5 : chaserSpeed;
        chaser += dir * speed * dt;
        chaser = Offset(
          chaser.dx.clamp(chaserRadius, size.width - chaserRadius),
          chaser.dy.clamp(chaserRadius, size.height - chaserRadius),
        );
      }

      // Colisión con el cazador
      if (!isShieldActive && (ball - chaser).distance <= radius + chaserRadius - 2) {
        _loseLife();
        return -1;
      }
    }

    // Colisión con obstáculos (si no tiene escudo activo)
    if (!isShieldActive) {
      final hitStatic = obstacles.any((r) => hits(ball, radius, r));
      final hitMoving = movingObstacles.any((m) => hits(ball, radius, m.rect));
      if (hitStatic || hitMoving) {
        _loseLife();
        return -1;
      }
    }

    // Recolección de objetivo
    if ((ball - target).distance <= radius + targetRadius) {
      score += 10 * currentLevel;
      if (score > highScore) highScore = score;
      targetsCollectedInLevel++;
      _spawnParticles(target, const Color(0xFF00E676), 16);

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