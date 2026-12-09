import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_gravity_ball/game.dart';

void main() {
  test('recoger objetivo suma diez puntos', () {
    final g = GravityGame()..reset(const Size(320, 500));
    g.running = true;
    g.target = g.ball;
    expect(g.step(Offset.zero, .016), 1);
    expect(g.score, 10);
  });

  test('choque resta una vida', () {
    final g = GravityGame()..reset(const Size(320, 500));
    g.running = true;
    g.ball = g.obstacles.first.center;
    expect(g.step(Offset.zero, .016), -1);
    expect(g.lives, 2);
  });

  test('nivel 6 activa cazador perseguidor que resta vida al tocar', () {
    final g = GravityGame()..reset(const Size(320, 500), level: 6);
    expect(g.hasChaser, isTrue);
    g.running = true;
    g.chaser = g.ball;
    expect(g.step(Offset.zero, .016), -1);
    expect(g.lives, 2);
  });

  test('pulso de giroscopio activa escudo temporal', () {
    final g = GravityGame()..reset(const Size(320, 500), level: 6);
    g.running = true;
    expect(g.triggerGyroPulse(), isTrue);
    expect(g.isShieldActive, isTrue);
    g.chaser = g.ball;
    expect(g.step(Offset.zero, .016), 0); // Escudo protege del impacto
    expect(g.lives, 3);
  });
}