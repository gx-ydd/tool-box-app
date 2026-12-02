import 'package:flutter_test/flutter_test.dart';
import 'package:zodiac/core/exceptions/app_exception.dart';
import 'package:zodiac/features/assets/domain/services/asset_ai_budget.dart';

void main() {
  group('AiTokenBudgetService', () {
    test('纯中文文本 Token 估算（保守偏高）', () {
      const service = AiTokenBudgetService();
      final estimate = service.estimate('生产服务器到期时间');
      expect(estimate.tokens, greaterThan(0));
      expect(estimate.estimated, isTrue);
      expect(estimate.chars, 9);
      // 9 个中文字 × 1.3 ≈ 11.7 → ceil 12
      expect(estimate.tokens, greaterThanOrEqualTo(11));
    });

    test('纯英文文本 Token 估算', () {
      const service = AiTokenBudgetService();
      final estimate = service.estimate('web-01 i-bp1001 203.0.113.12');
      expect(estimate.tokens, greaterThan(0));
      expect(estimate.estimated, isTrue);
    });

    test('中英文混合 Token 估算', () {
      const service = AiTokenBudgetService();
      final estimate = service.estimate('阿里云 ECS i-bp1001 2核4G');
      expect(estimate.tokens, greaterThan(0));
      expect(estimate.bytes, greaterThan(estimate.chars));
    });

    test('空文本返回零', () {
      const service = AiTokenBudgetService();
      final estimate = service.estimate('');
      expect(estimate.tokens, 0);
      expect(estimate.chars, 0);
    });

    test('estimateAll 累加多段', () {
      const service = AiTokenBudgetService();
      final total = service.estimateAll(<String>['阿里云', 'i-bp1001', '到期']);
      expect(total.tokens, greaterThan(0));
    });

    test('批次预算计算包含 System Prompt 与用户数据', () {
      const service = AiTokenBudgetService();
      final budget = service.computeBatchBudget(
        systemPrompt: '你是 IT 资产数据提取助手。',
        userPayload: 'row_id\tname\nR1\tweb-01',
      );
      expect(budget.totalInput, greaterThan(0));
      expect(budget.system.tokens, greaterThan(0));
      expect(budget.user.tokens, greaterThan(0));
      expect(budget.protocolOverhead, 256);
    });

    test('预算内批次 withinBudget 为真', () {
      const service = AiTokenBudgetService();
      final budget = service.computeBatchBudget(
        systemPrompt: '提示词',
        userPayload: '短数据',
      );
      expect(budget.withinBudget, isTrue);
    });

    test('computeBatchSize 受 assetBatchMaxSize 上限约束', () {
      const service = AiTokenBudgetService();
      final size = service.computeBatchSize(
        perAssetTokens: 10,
        headerTokens: 50,
      );
      // 默认 assetBatchMaxSize=20。
      expect(size, lessThanOrEqualTo(20));
    });

    test('单条资产超限时 computeBatchSize 返回 0', () {
      const service = AiTokenBudgetService();
      final size = service.computeBatchSize(
        perAssetTokens: 100000,
        headerTokens: 100,
      );
      expect(size, 0);
    });

    test('isSingleAssetOverBudget 判断单条超限', () {
      const service = AiTokenBudgetService();
      final over = service.isSingleAssetOverBudget(
        perAssetTokens: 100000,
        headerTokens: 100,
        systemPromptTokens: 200,
      );
      expect(over, isTrue);
    });

    test('estimateBatchCount 计算批次数', () {
      const service = AiTokenBudgetService();
      final count = service.estimateBatchCount(
        assetCount: 50,
        perAssetTokens: 50,
        headerTokens: 100,
      );
      expect(count, greaterThan(0));
    });

    test('validate 拒绝过小配置', () {
      const service = AiTokenBudgetService(
        config: AiBudgetConfig(modelContextWindow: 1000, maxOutputTokens: 100),
      );
      expect(service.validate, throwsA(isA<AppException>()));
    });

    test('validate 拒绝输入超过容量', () {
      const service = AiTokenBudgetService(
        config: AiBudgetConfig(
          modelContextWindow: 8000,
          maxInputTokens: 8000,
          maxOutputTokens: 1000,
        ),
      );
      expect(service.validate, throwsA(isA<AppException>()));
    });

    test('AiBudgetConfig.perBatchInputBudget 扣除协议开销', () {
      const config = AiBudgetConfig(maxInputTokens: 5000);
      expect(config.perBatchInputBudget, 5000 - 256);
    });

    test('AiBudgetConfig.availableInputBudget 扣除输出与余量', () {
      const config = AiBudgetConfig(
        modelContextWindow: 32000,
        maxOutputTokens: 4096,
        tokenSafetyMargin: 1024,
      );
      expect(config.availableInputBudget, 32000 - 4096 - 1024);
    });

    test('AiBudgetConfig 向后兼容：fromJson 缺失字段回退默认', () {
      final config = AiBudgetConfig.fromJson(<String, dynamic>{});
      expect(config.modelContextWindow, 32000);
      expect(config.assetBatchMaxSize, 20);
    });

    test('UTF-8 字节数计算正确', () {
      expect(AiTokenBudgetService.utf8Length('A'), 1); // ASCII
      expect(AiTokenBudgetService.utf8Length('中'), 3); // CJK
      expect(AiTokenBudgetService.utf8Length('A中'), 4);
    });
  });
}
