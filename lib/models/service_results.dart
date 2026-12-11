class ApiCheckResult {
  const ApiCheckResult({required this.success, required this.message});

  final bool success;
  final String message;
}

class ModelFetchResult {
  const ModelFetchResult({required this.models, this.errorMessage});

  final List<String> models;
  final String? errorMessage;

  bool get success => errorMessage == null;
}

class ChatCompletionResult {
  const ChatCompletionResult({
    required this.success,
    this.content,
    this.errorMessage,
    this.totalTokens,
    this.usedReasoning = false,
  });

  final bool success;
  final String? content;
  final String? errorMessage;

  /// [content] 是不是「正文为空、从思考字段里捞回来的」。
  ///
  /// 真·正文和捞回来的思考在语义上不等价：重说/灵感拿到哪个都能用，但摘要
  /// 不能拿思考当原文，否则摘要会被思考腔污染。调用方按需拒绝。
  final bool usedReasoning;

  /// 服务端回报的本次用量(usage.total_tokens / input+output 之和)。
  /// 多数兼容端点不回传时为 null。
  final int? totalTokens;
}
