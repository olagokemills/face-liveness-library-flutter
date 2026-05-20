import 'package:face_validator_flt/face_liveness.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  String? startupMessage;
  if (kIsWeb) {
    try {
      await preloadFaceLivenessModels();
      startupMessage = 'Models preloaded';
    } catch (error) {
      startupMessage = error.toString();
    }
  }

  runApp(FaceLivenessExampleApp(startupMessage: startupMessage));
}

class FaceLivenessExampleApp extends StatelessWidget {
  const FaceLivenessExampleApp({super.key, this.startupMessage});

  final String? startupMessage;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Face Liveness Example',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F766E)),
        useMaterial3: true,
      ),
      home: FaceLivenessExamplePage(startupMessage: startupMessage),
    );
  }
}

class FaceLivenessExamplePage extends StatefulWidget {
  const FaceLivenessExamplePage({super.key, this.startupMessage});

  final String? startupMessage;

  @override
  State<FaceLivenessExamplePage> createState() =>
      _FaceLivenessExamplePageState();
}

class _FaceLivenessExamplePageState extends State<FaceLivenessExamplePage> {
  late String _status = widget.startupMessage ?? 'Not started';
  FaceLivenessResult? _lastResult;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Face liveness')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FaceLiveness(
                  showDebug: true,
                  options: const FaceDetectionOptions(),
                  onFaceDetectionStatusChange: (isValid) {
                    setState(() {
                      _status = isValid ? 'Face aligned' : 'Align your face';
                    });
                  },
                  onError: (message) {
                    setState(() => _status = message);
                  },
                  onCompleted: (result) {
                    setState(() {
                      _lastResult = result;
                      _status = 'Completed';
                    });
                  },
                ),
                const SizedBox(height: 20),
                Text(_status, textAlign: TextAlign.center),
                if (_lastResult != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Snapshot: ${_lastResult!.snapshot.lengthInBytes} bytes, '
                    'Video: ${_lastResult!.video?.lengthInBytes ?? 0} bytes',
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
