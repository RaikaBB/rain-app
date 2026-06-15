import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

void main() {
  runApp(const RainApp());
}

class RainApp extends StatelessWidget {
  const RainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rain App',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: const RainHomePage(),
    );
  }
}

class RainHomePage extends StatefulWidget {
  const RainHomePage({super.key});

  @override
  State<RainHomePage> createState() => _RainHomePageState();
}

class _RainHomePageState extends State<RainHomePage> {
  Position? _position;
  RainForecast? _forecast;
  String _message = '現在地から雨の予報を調べます。';
  bool _isLoading = false;

  Future<void> _getRainForecast() async {
    setState(() {
      _isLoading = true;
      _message = '現在地と雨雲の予報を確認しています...';
    });

    try {
      final position = await _getCurrentPosition();
      final forecast = await _fetchRainForecast(position);

      if (!mounted) return;

      setState(() {
        _position = position;
        _forecast = forecast;
        _message = forecast.message;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _message = error.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<Position> _getCurrentPosition() async {
    final isServiceEnabled = await Geolocator.isLocationServiceEnabled();

    if (!isServiceEnabled) {
      throw Exception('端末の位置情報サービスをオンにしてください。');
    }

    var permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      throw Exception('位置情報の利用が許可されませんでした。');
    }

    if (permission == LocationPermission.deniedForever) {
      throw Exception('位置情報の利用が常に拒否されています。端末の設定画面から権限を許可してください。');
    }

    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
      ),
    );
  }

  Future<RainForecast> _fetchRainForecast(Position position) async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': position.latitude.toString(),
      'longitude': position.longitude.toString(),
      'minutely_15': 'precipitation',
      'forecast_days': '1',
      'timezone': 'auto',
    });

    final response = await http.get(uri);

    if (response.statusCode != 200) {
      throw Exception('雨の予報を取得できませんでした。しばらくしてから再試行してください。');
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final minutely = json['minutely_15'] as Map<String, dynamic>?;

    if (minutely == null) {
      throw Exception('雨の予報データが見つかりませんでした。');
    }

    final times = (minutely['time'] as List<dynamic>?)?.cast<String>();
    final precipitation = (minutely['precipitation'] as List<dynamic>?)
        ?.map((value) => (value as num).toDouble())
        .toList();

    if (times == null ||
        precipitation == null ||
        times.isEmpty ||
        times.length != precipitation.length) {
      throw Exception('雨の予報データを読み取れませんでした。');
    }

    return RainForecast.fromMinutelyForecast(
      times: times,
      precipitation: precipitation,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isRaining = _forecast?.isRainingNow ?? false;

    return Scaffold(
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 700),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isRaining
                ? const [
                    Color(0xFF14213D),
                    Color(0xFF284B63),
                    Color(0xFF6C809A),
                  ]
                : const [
                    Color(0xFF7CC7FF),
                    Color(0xFFDDEFFF),
                    Color(0xFFF8F2DE),
                  ],
          ),
        ),
        child: Stack(
          children: [
            if (isRaining) const RainAnimation(),
            if (!isRaining) const AfterRainAnimation(),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 12),
                    Text(
                      '雨予報アプリ',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            shadows: const [
                              Shadow(
                                blurRadius: 12,
                                color: Colors.black26,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                    ),
                    const Spacer(),
                    ForecastCard(
                      message: _message,
                      position: _position,
                      forecast: _forecast,
                      isLoading: _isLoading,
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: _isLoading ? null : _getRainForecast,
                      icon: _isLoading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location),
                      label: Text(_isLoading ? '確認中...' : '現在地から雨予報を確認'),
                    ),
                    const Spacer(),
                    Text(
                      'Open-Meteo の15分ごとの降水予報を使用しています。',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Colors.white.withOpacity(0.85),
                          ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ForecastCard extends StatelessWidget {
  const ForecastCard({
    required this.message,
    required this.position,
    required this.forecast,
    required this.isLoading,
    super.key,
  });

  final String message;
  final Position? position;
  final RainForecast? forecast;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final isRaining = forecast?.isRainingNow ?? false;
    final icon = isRaining ? Icons.water_drop : Icons.wb_sunny_outlined;

    return Card(
      color: Colors.white.withOpacity(0.88),
      elevation: 10,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              child: Icon(
                icon,
                key: ValueKey(icon),
                color: isRaining ? Colors.indigo : Colors.orangeAccent,
                size: 64,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: RainInfoTile(
                    title: '雨が降るまで',
                    value: forecast?.rainStartsInText ?? '--',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: RainInfoTile(
                    title: '雨が止むまで',
                    value: forecast?.rainStopsInText ?? '--',
                  ),
                ),
              ],
            ),
            if (position != null) ...[
              const SizedBox(height: 20),
              Text(
                '緯度: ${position!.latitude.toStringAsFixed(5)} / '
                '経度: ${position!.longitude.toStringAsFixed(5)}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (isLoading) ...[
              const SizedBox(height: 20),
              const LinearProgressIndicator(),
            ],
          ],
        ),
      ),
    );
  }
}

class RainInfoTile extends StatelessWidget {
  const RainInfoTile({
    required this.title,
    required this.value,
    super.key,
  });

  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.indigo.withOpacity(0.08),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Text(
            value,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
        ],
      ),
    );
  }
}

class RainForecast {
  const RainForecast({
    required this.isRainingNow,
    required this.rainStartsInMinutes,
    required this.rainStopsInMinutes,
  });

  final bool isRainingNow;
  final int? rainStartsInMinutes;
  final int? rainStopsInMinutes;

  String get rainStartsInText {
    if (isRainingNow) return '降っています';
    if (rainStartsInMinutes == null) return '予報なし';
    if (rainStartsInMinutes == 0) return 'まもなく';
    return '約$rainStartsInMinutes分';
  }

  String get rainStopsInText {
    if (!isRainingNow) return '降っていません';
    if (rainStopsInMinutes == null) return '予報なし';
    if (rainStopsInMinutes == 0) return 'まもなく';
    return '約$rainStopsInMinutes分';
  }

  String get message {
    if (isRainingNow) {
      if (rainStopsInMinutes == null) {
        return '現在雨が降っています。しばらく続く見込みです。';
      }

      return '現在雨が降っています。あと約$rainStopsInMinutes分で止む予報です。';
    }

    if (rainStartsInMinutes == null) {
      return 'しばらく雨は降らない予報です。';
    }

    return 'あと約$rainStartsInMinutes分で雨が降る予報です。';
  }

  factory RainForecast.fromMinutelyForecast({
    required List<String> times,
    required List<double> precipitation,
  }) {
    final now = DateTime.now();
    final startIndex = times.indexWhere((time) {
      final forecastTime = DateTime.parse(time);
      return !forecastTime.isBefore(now);
    });
    final safeStartIndex = startIndex == -1 ? 0 : startIndex;
    final isRainingNow = precipitation[safeStartIndex] > 0;

    int? rainStartsInMinutes;
    int? rainStopsInMinutes;

    if (isRainingNow) {
      final stopIndex = _findNextIndex(
        precipitation,
        safeStartIndex,
        (value) => value <= 0,
      );
      rainStopsInMinutes = _minutesUntil(times, safeStartIndex, stopIndex);
    } else {
      final startRainIndex = _findNextIndex(
        precipitation,
        safeStartIndex,
        (value) => value > 0,
      );
      rainStartsInMinutes = _minutesUntil(times, safeStartIndex, startRainIndex);
    }

    return RainForecast(
      isRainingNow: isRainingNow,
      rainStartsInMinutes: rainStartsInMinutes,
      rainStopsInMinutes: rainStopsInMinutes,
    );
  }

  static int? _findNextIndex(
    List<double> values,
    int startIndex,
    bool Function(double value) test,
  ) {
    for (var index = startIndex; index < values.length; index++) {
      if (test(values[index])) return index;
    }

    return null;
  }

  static int? _minutesUntil(
    List<String> times,
    int startIndex,
    int? targetIndex,
  ) {
    if (targetIndex == null) return null;

    final startTime = DateTime.parse(times[startIndex]);
    final targetTime = DateTime.parse(times[targetIndex]);
    final minutes = targetTime.difference(startTime).inMinutes;

    return minutes < 0 ? 0 : minutes;
  }
}

class RainAnimation extends StatefulWidget {
  const RainAnimation({super.key});

  @override
  State<RainAnimation> createState() => _RainAnimationState();
}

class _RainAnimationState extends State<RainAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return CustomPaint(
          painter: RainPainter(progress: _controller.value),
          size: Size.infinite,
        );
      },
    );
  }
}

class RainPainter extends CustomPainter {
  RainPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.42)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < 70; i++) {
      final x = (i * 47) % size.width;
      final y = ((i * 83) + progress * size.height * 1.4) % size.height;
      canvas.drawLine(
        Offset(x, y),
        Offset(x - 14, y + 36),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant RainPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

class AfterRainAnimation extends StatefulWidget {
  const AfterRainAnimation({super.key});

  @override
  State<AfterRainAnimation> createState() => _AfterRainAnimationState();
}

class _AfterRainAnimationState extends State<AfterRainAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return CustomPaint(
          painter: AfterRainPainter(progress: _controller.value),
          size: Size.infinite,
        );
      },
    );
  }
}

class AfterRainPainter extends CustomPainter {
  AfterRainPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final sunPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.yellowAccent.withOpacity(0.65),
          Colors.orangeAccent.withOpacity(0),
        ],
      ).createShader(
        Rect.fromCircle(
          center: Offset(size.width * 0.82, size.height * 0.16),
          radius: 130 + progress * 20,
        ),
      );

    canvas.drawCircle(
      Offset(size.width * 0.82, size.height * 0.16),
      130 + progress * 20,
      sunPaint,
    );

    final rainbowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;

    final colors = [
      Colors.redAccent,
      Colors.orangeAccent,
      Colors.yellowAccent,
      Colors.greenAccent,
      Colors.lightBlueAccent,
      Colors.purpleAccent,
    ];

    for (var i = 0; i < colors.length; i++) {
      rainbowPaint.color = colors[i].withOpacity(0.18 + progress * 0.18);
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(size.width * 0.5, size.height * 0.76),
          width: size.width * (1.18 - i * 0.07),
          height: size.height * (0.58 - i * 0.03),
        ),
        math.pi,
        math.pi,
        false,
        rainbowPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant AfterRainPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
