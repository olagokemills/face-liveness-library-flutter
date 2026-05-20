import 'package:face_validator_flt/face_liveness.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows idle state and unsupported error on non-web test platform',
      (tester) async {
    String? error;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FaceLiveness(
            onError: (message) => error = message,
          ),
        ),
      ),
    );

    expect(find.text('Start verification'), findsOneWidget);
    await tester.tap(find.text('Start verification'));
    await tester.pump();

    expect(error, 'Face liveness is only supported on Flutter web.');
    expect(
      find.text('Face liveness is only supported on Flutter web.'),
      findsOneWidget,
    );
  });

  testWidgets('shows debug panel when enabled', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: FaceLiveness(showDebug: true),
        ),
      ),
    );

    expect(find.text('Model Loaded: false'), findsOneWidget);
    expect(find.text('Camera Ready: false'), findsOneWidget);
    expect(find.text('Stage: idle'), findsOneWidget);
  });
}
