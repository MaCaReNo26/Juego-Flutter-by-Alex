# Gravity Ball – Juego Móvil con Sensores

Aplicación móvil desarrollada con **Flutter y Dart** que implementa un videojuego arcade basado en física, donde el movimiento del jugador se controla mediante los sensores inerciales del dispositivo: acelerómetro y giroscopio.

El juego cuenta con 10 niveles de dificultad progresiva, obstáculos dinámicos, objetivos coleccionables, un enemigo perseguidor y un sistema de puntuación con persistencia local. También incorpora efectos visuales, sonidos, vibración y controles táctiles como alternativa cuando no se dispone de sensores físicos.

## Descripción del Proyecto

En Gravity Ball, el jugador debe controlar una esfera mediante la inclinación del teléfono, recoger los objetivos distribuidos en el escenario y alcanzar el portal de salida antes de que termine el tiempo.

Durante la partida deberá evitar obstáculos móviles, paredes y otros elementos que dificultan el recorrido. A partir del nivel 6 aparece un enemigo que persigue al jugador, aumentando la dificultad de los últimos niveles.

La aplicación separa la lógica del juego y los cálculos físicos de la interfaz gráfica y la gestión de los sensores, facilitando el mantenimiento y la organización del código.

## Estructura del Proyecto

```text
flutter_gravity_ball/
├── assets/
│   └── images/
│       ├── background.png
│       └── player_avatar.png
├── lib/
│   ├── game.dart
│   └── main.dart
├── test/
│   └── game_test.dart
├── android/
└── pubspec.yaml
```

**Principales archivos:**

- `game.dart`: contiene la lógica del juego, movimiento, físicas, colisiones, niveles, enemigos, puntuación y renderizado.
- `main.dart`: gestiona la interfaz, lectura de sensores, calibración, controles, HUD y almacenamiento del progreso.
- `game_test.dart`: contiene las pruebas automatizadas del proyecto.

## Funcionalidades

### 1. Control mediante sensores

- **Acelerómetro:** permite mover la esfera en los ejes horizontal y vertical según la inclinación del dispositivo, mediante el paquete `sensors_plus`.
- **Giroscopio:** detecta movimientos bruscos del teléfono. Cuando la velocidad angular supera el umbral establecido de 6.5, activa un escudo temporal.
- **Calibración:** permite establecer la posición actual del dispositivo como punto de referencia para el control.
- **Controles táctiles:** incorpora botones direccionales como alternativa cuando no se detectan sensores físicos.

### 2. Mecánicas y niveles

- **10 niveles:** la dificultad aumenta progresivamente mediante cambios en la velocidad, el tiempo disponible, los objetivos y los obstáculos.
- **Enemigo perseguidor:** aparece desde el nivel 6 y sigue los movimientos del jugador. Su velocidad aumenta conforme avanza la partida.
- **Sistema de estrellas:** cada nivel incluye tres estrellas opcionales que otorgan puntos adicionales y afectan la calificación final.
- **Sistema de combos:** permite obtener multiplicadores de puntuación al recoger objetivos consecutivamente dentro de un intervalo de tiempo.
- **Temporizador:** establece un límite de tiempo para completar cada nivel.
- **Pausa:** permite detener temporalmente la partida.
- **Gestión del ciclo de vida:** el juego detiene su ejecución cuando la aplicación pasa a segundo plano.

### 3. Gráficos y efectos

- **Renderizado con Canvas:** utiliza `CustomPainter` para dibujar los elementos del escenario.
- **Efectos visuales:** incorpora partículas, estelas de movimiento, indicadores de estado y efectos de escudo.
- **Imágenes personalizadas:** permite utilizar recursos gráficos mediante `ui.Image`.
- **Retroalimentación háptica:** utiliza `HapticFeedback` para diferenciar eventos como rebotes, recolecciones y activación del escudo.
- **Efectos de sonido:** utiliza `SystemSound` para acompañar las acciones principales del juego.

### 4. Almacenamiento del progreso

Mediante el paquete `shared_preferences`, la aplicación conserva información de las partidas entre ejecuciones:

- Puntuación máxima alcanzada.
- Nivel más alto desbloqueado.
- Estrellas obtenidas en cada nivel.

## Tecnologías y Herramientas

| Tecnología | Uso |
|---|---|
| Flutter | Desarrollo de la aplicación móvil |
| Dart | Lenguaje de programación |
| sensors_plus | Lectura del acelerómetro y giroscopio |
| shared_preferences | Persistencia local |
| CustomPainter / Canvas | Renderizado de los escenarios |
| HapticFeedback | Vibración del dispositivo |
| SystemSound | Efectos de sonido |
| Android SDK | Compilación y ejecución en Android |

## Requisitos

- Flutter SDK 3.x o superior.
- Dart SDK.
- Android Studio y Android SDK.
- Dispositivo Android para probar los sensores físicos.

Se recomienda utilizar un teléfono real para comprobar el funcionamiento del acelerómetro y el giroscopio.

## Instalación

**1. Clonar el repositorio**

```bash
git clone https://github.com/MaCaReNo26/Juego-Flutter-by-Alex.git
cd flutter_gravity_ball
```

**2. Instalar las dependencias**

```bash
flutter pub get
```

**3. Comprobar el proyecto**

```bash
flutter analyze
```

**4. Ejecutar las pruebas**

```bash
flutter test
```

**5. Iniciar la aplicación**

Conectar un dispositivo Android y ejecutar:

```bash
flutter run
```

**6. Generar el APK**

Para generar la versión de producción:

```bash
flutter build apk --release
```

El archivo generado se encuentra en:

```text
build/app/outputs/flutter-apk/app-release.apk
```

## Capturas de Pantalla

Las siguientes secciones están destinadas a mostrar las principales pantallas y mecánicas del juego.

| Pantalla principal y HUD | Jugabilidad y sensores |
|---|---|
| <!-- Captura de pantalla principal --> | <!-- Captura de jugabilidad --> |

| Escudo y enemigo perseguidor | Niveles y puntuación |
|---|---|
| <!-- Captura del escudo --> | <!-- Captura del progreso --> |

## Autor

**Alex Suárez**

Escuela Politécnica Nacional (EPN)  
Tecnología Superior en Desarrollo de Software

**Asignatura:** Desarrollo de Aplicaciones Móviles
