import 'dart:async';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

class AudioService {
  static final AudioService instance = AudioService._internal();
  AudioService._internal();

  final AudioPlayer _player = AudioPlayer();
  Timer? _timer;
  bool _isEnabled = true;
  int _currentIndex = 0;
  bool _isPlaying = false;

  bool get isPlaying => _isPlaying;

  // Curated Adhkar list with matched high-quality audio files
  static const List<Map<String, String>> adhkar = [
    {
      'text': 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
      'display': 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
      'file': 'bismillah.mp3',
    },
    {
      'text': 'الحمد لله رب العالمين',
      'display': 'الْحَمْدُ لِلَّهِ رَبِّ الْعَالَمِينَ',
      'file': 'alhamdulillah.mp3',
    },
    {
      'text': 'سبحان الله واستغفر الله',
      'display': 'فَسَبِّحْ بِحَمْدِ رَبِّكَ وَاسْتَغْفِرْهُ ۚ إِنَّهُ كَانَ تَوَّابًا',
      'file': 'tasbeeh_istighfar.mp3',
    },
    {
      'text': 'قل هو الله أحد',
      'display': 'قُلْ هُوَ اللَّهُ أَحَدٌ ۝ اللَّهُ الصَّمَدُ',
      'file': 'tawheed.mp3',
    },
    {
      'text': 'فاذكروني أذكركم',
      'display': 'فَاذْكُرُونِي أَذْكُرْكُمْ وَاشْكُرُوا لِي وَلَا تَكْفُرُونِ',
      'file': 'uthkurooni.mp3',
    },
    {
      'text': 'الصلاة على النبي',
      'display': 'اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ',
      'file': 'salat_ala_nabi.mp3',
    },
    {
      'text': 'حسبنا الله ونعم الوكيل',
      'display': 'حَسْبُنَا اللَّهُ وَنِعْمَ الْوَكِيلُ',
      'file': 'hasbuna_allah.mp3',
    },
    {
      'text': 'آية الكرسي',
      'display': 'اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ',
      'file': 'ayat_alkursi.mp3',
    },
  ];

  String get currentDhikr => adhkar[_currentIndex]['display']!;
  bool get isEnabled => _isEnabled;

  void startPeriodicAdhkar({
    Duration interval = const Duration(minutes: 2),
    Function(String)? onDhikrChanged,
  }) {
    _timer?.cancel();

    // Play initial dhikr after 3 seconds so the user can verify sound immediately
    Future.delayed(const Duration(seconds: 3), () {
      if (_isEnabled) {
        onDhikrChanged?.call(adhkar[_currentIndex]['display']!);
        playCurrentDhikr();
      }
    });

    // Then repeat every interval (default: 2 minutes)
    _timer = Timer.periodic(interval, (_) {
      if (_isEnabled) {
        _currentIndex = (_currentIndex + 1) % adhkar.length;
        onDhikrChanged?.call(adhkar[_currentIndex]['display']!);
        playCurrentDhikr();
      }
    });
  }

  Future<void> playCurrentDhikr() async {
    if (!_isEnabled) return;
    final currentItem = adhkar[_currentIndex];
    final fileName = currentItem['file'] ?? '';
    await _playSound(fileName);
  }

  Future<void> playNextDhikr(Function(String)? onDhikrChanged) async {
    _currentIndex = (_currentIndex + 1) % adhkar.length;
    onDhikrChanged?.call(adhkar[_currentIndex]['display']!);
    await playCurrentDhikr();
  }

  Future<void> _playSound(String fileName) async {
    if (fileName.isEmpty) return;

    try {
      _isPlaying = true;
      final exeDir = File(Platform.resolvedExecutable).parent.path;

      // Search for file on disk
      final candidates = <String>[
        p.join(exeDir, 'audio', fileName),
        p.join(exeDir, 'data', 'flutter_assets', 'assets', 'audio', fileName),
        p.join(Directory.current.path, 'audio', fileName),
        p.join(Directory.current.path, 'assets', 'audio', fileName),
      ];

      // Also search up parent directories
      Directory dir = Directory(exeDir);
      for (int i = 0; i < 5; i++) {
        candidates.add(p.join(dir.path, 'audio', fileName));
        candidates.add(p.join(dir.path, 'assets', 'audio', fileName));
        final parent = dir.parent;
        if (parent.path == dir.path) break;
        dir = parent;
      }

      String? resolvedPath;
      for (final path in candidates) {
        final f = File(path);
        if (f.existsSync() && f.lengthSync() > 0) {
          resolvedPath = path;
          break;
        }
      }

      // If not on disk, extract from assets to temp/app directory
      if (resolvedPath == null) {
        try {
          final tempDir = await getTemporaryDirectory();
          final targetFile = File(p.join(tempDir.path, 'aychouni_audio', fileName));
          if (!targetFile.existsSync() || targetFile.lengthSync() == 0) {
            final byteData = await rootBundle.load('assets/audio/$fileName');
            await targetFile.parent.create(recursive: true);
            await targetFile.writeAsBytes(
              byteData.buffer.asUint8List(byteData.offsetInBytes, byteData.lengthInBytes),
              flush: true,
            );
          }
          if (targetFile.existsSync() && targetFile.lengthSync() > 0) {
            resolvedPath = targetFile.path;
          }
        } catch (e) {
          debugPrint('Error extracting audio asset: $e');
        }
      }

      if (resolvedPath != null) {
        debugPrint('Playing audio from: $resolvedPath');
        await _player.stop();
        await _player.setVolume(1.0);
        await _player.play(DeviceFileSource(resolvedPath));
      } else {
        // Fallback to AssetSource directly
        await _player.stop();
        await _player.setVolume(1.0);
        await _player.play(AssetSource('audio/$fileName'));
      }
    } catch (e) {
      debugPrint('Adhkar audio playback notice: $e');
    } finally {
      _isPlaying = false;
    }
  }

  void toggle() {
    _isEnabled = !_isEnabled;
    if (!_isEnabled) {
      _player.stop();
    }
  }

  void dispose() {
    _timer?.cancel();
    _player.dispose();
  }
}
