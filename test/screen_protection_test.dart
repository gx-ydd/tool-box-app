import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/app/router/route_path.dart';
import 'package:zodiac/core/security/screen_protection_service.dart';
import 'package:zodiac/core/security/sensitive_area.dart';
import 'package:zodiac/core/security/sensitive_data_guard.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('app.zodiac/screen');
  late List<bool> secureCalls;
  String? platformReply;

  setUp(() {
    secureCalls = <bool>[];
    platformReply = 'enabled';
    ScreenProtectionService.instance.resetForTest();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'setSecure') {
            final args = (call.arguments as Map).cast<Object?, Object?>();
            secureCalls.add(args['secure'] == true);
            return platformReply;
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    ScreenProtectionService.instance.resetForTest();
  });

  group('引用计数', () {
    test('嵌套敏感页面：全部退出后才解除保护', () async {
      final service = ScreenProtectionService.instance;
      await service.enter();
      await service.enter();
      expect(service.activeDepth, 2);
      expect(secureCalls, <bool>[true]);
      expect(service.isProtectionActive, isTrue);

      await service.leave();
      expect(service.activeDepth, 1);
      expect(secureCalls, <bool>[true], reason: '父页面仍在，不得提前解除');

      await service.leave();
      expect(service.activeDepth, 0);
      expect(secureCalls, <bool>[true, false]);
      expect(service.isProtectionActive, isFalse);
    });

    test('重复 leave 不会把计数减成负数', () async {
      final service = ScreenProtectionService.instance;
      await service.leave();
      await service.leave();
      expect(service.activeDepth, 0);
      expect(secureCalls, isEmpty);
    });

    test('回到前台刷新会重新确认保护状态', () async {
      final service = ScreenProtectionService.instance;
      await service.enter();
      await service.refresh();
      expect(secureCalls, <bool>[true, true], reason: 'refresh 必须强制重申');
    });

    test('平台不支持时静默降级，不阻塞页面', () async {
      platformReply = 'unsupported';
      final service = ScreenProtectionService.instance;
      await service.enter();
      expect(service.isUnsupported, isTrue);
      expect(service.isProtectionActive, isFalse);
      // 后续操作不再调用原生，也不抛错。
      await service.leave();
      await service.refresh();
      expect(secureCalls, <bool>[true]);
    });

    test('通道缺失（桌面/测试）时不抛异常', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      final service = ScreenProtectionService.instance;
      await service.enter();
      expect(service.isUnsupported, isTrue);
      expect(service.activeDepth, 1);
      await service.leave();
      expect(service.activeDepth, 0);
    });
  });

  group('SensitiveArea 组件', () {
    testWidgets('挂载时开启、卸载时关闭', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SensitiveArea(child: Scaffold(body: Text('验证码'))),
        ),
      );
      await tester.pump();
      expect(secureCalls, <bool>[true]);

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('普通页面'))),
      );
      await tester.pump();
      expect(secureCalls, <bool>[true, false]);
    });

    testWidgets('嵌套路由：子页面退出后父页面仍受保护', (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: const SensitiveArea(child: Scaffold(body: Text('列表'))),
        ),
      );
      await tester.pump();
      expect(secureCalls, <bool>[true]);

      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              const SensitiveArea(child: Scaffold(body: Text('详情'))),
        ),
      );
      await tester.pumpAndSettle();
      expect(ScreenProtectionService.instance.activeDepth, 2);

      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(ScreenProtectionService.instance.activeDepth, 1);
      expect(secureCalls, <bool>[true], reason: '返回列表页时不得解除保护');
    });
  });

  group('敏感路由判定', () {
    test('MFA、备份、安全设置属于敏感页面', () {
      expect(SensitiveDataGuard.isSensitiveLocation(RoutePath.mfa), isTrue);
      expect(
        SensitiveDataGuard.isSensitiveLocation(RoutePath.mfaAccountOf('x')),
        isTrue,
      );
      expect(
        SensitiveDataGuard.isSensitiveLocation(RoutePath.mfaBackup),
        isTrue,
      );
      expect(SensitiveDataGuard.isSensitiveLocation(RoutePath.backup), isTrue);
      expect(
        SensitiveDataGuard.isSensitiveLocation(RoutePath.securitySettings),
        isTrue,
      );
      expect(
        SensitiveDataGuard.isSensitiveLocation(RoutePath.pending),
        isFalse,
      );
      expect(
        SensitiveDataGuard.isSensitiveLocation(RoutePath.knowledge),
        isFalse,
      );
    });
  });
}
