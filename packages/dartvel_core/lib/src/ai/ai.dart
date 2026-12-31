/// Dartvel AI: typed JSON values, the tool registry, the adapter contract, and
/// the concrete provider adapters that talk to real AI services over HTTP.
library dartvel_core.ai;

import 'dart:async';
import 'dart:convert';

import '../http/transport.dart';

typedef DVJsonObject = Map<String, DVJsonValue>;
typedef DVAIToolHandler = FutureOr<DVJsonValue> Function(DVJsonObject input);

sealed class DVJsonValue {
  const DVJsonValue();
}

class DVJsonNull extends DVJsonValue {
  const DVJsonNull();
}

class DVJsonString extends DVJsonValue {
  final String value;
  const DVJsonString(this.value);
}

class DVJsonNumber extends DVJsonValue {
  final num value;
  const DVJsonNumber(this.value);
}

class DVJsonBool extends DVJsonValue {
  final bool value;
  const DVJsonBool(this.value);
}

class DVJsonList extends DVJsonValue {
  final List<DVJsonValue> value;
  const DVJsonList(this.value);
}

class DVJsonMap extends DVJsonValue {
  final DVJsonObject value;
  const DVJsonMap(this.value);
}

/// Converts between Dartvel's typed [DVJsonValue] tree and the plain
/// `Object?` tree that `dart:convert` produces and consumes.
class DVJsonCodec {
  const DVJsonCodec._();

  static Object? toJson(DVJsonValue value) => switch (value) {
        DVJsonNull() => null,
        DVJsonString(value: final text) => text,
        DVJsonNumber(value: final number) => number,
        DVJsonBool(value: final flag) => flag,
        DVJsonList(value: final items) => items.map(toJson).toList(),
        DVJsonMap(value: final entries) => toJsonObject(entries),
      };

  static Map<String, Object?> toJsonObject(DVJsonObject object) =>
      <String, Object?>{
        for (final entry in object.entries) entry.key: toJson(entry.value),
      };

  static DVJsonValue fromJson(Object? value) {
    if (value == null) return const DVJsonNull();
    if (value is String) return DVJsonString(value);
    if (value is bool) return DVJsonBool(value);
    if (value is num) return DVJsonNumber(value);
    if (value is List) {
      return DVJsonList(value.map(fromJson).toList(growable: false));
    }
    if (value is Map) {
      return DVJsonMap(<String, DVJsonValue>{
        for (final entry in value.entries)
          entry.key.toString(): fromJson(entry.value),
      });
    }
    throw ArgumentError.value(
      value,
      'value',
      'Values of type ${value.runtimeType} cannot be represented as DVJsonValue.',
    );
  }

  static DVJsonObject fromJsonObject(Map<String, Object?> object) =>
      <String, DVJsonValue>{
        for (final entry in object.entries) entry.key: fromJson(entry.value),
      };
}

/// A registered AI tool: the handler plus the description and JSON Schema a
/// provider needs in order to decide when to call it.
class DVAIToolDefinition {
  final String name;
  final String description;

  /// JSON Schema object describing the tool's input.
  final DVJsonObject parameters;
  final DVAIToolHandler handler;

  const DVAIToolDefinition({
    required this.name,
    required this.handler,
    this.description = '',
    this.parameters = const <String, DVJsonValue>{},
  });

  /// The schema sent to providers. A tool that declared no parameters is
  /// advertised as an object with no properties rather than omitted, because
  /// every provider requires a schema on each tool.
  Map<String, Object?> get jsonSchema => parameters.isEmpty
      ? <String, Object?>{
          'type': 'object',
          'properties': <String, Object?>{},
        }
      : DVJsonCodec.toJsonObject(parameters);
}

class DVAIToolRegistry {
  static final Map<String, DVAIToolDefinition> _tools = {};

  const DVAIToolRegistry();

  void register(
    String name,
    DVAIToolHandler handler, {
    String description = '',
    DVJsonObject parameters = const <String, DVJsonValue>{},
  }) {
    if (name.trim().isEmpty) {
      throw ArgumentError.value(name, 'name', 'AI tool names cannot be empty.');
    }
    _tools[name] = DVAIToolDefinition(
      name: name,
      handler: handler,
      description: description,
      parameters: parameters,
    );
  }

  void registerDefinition(DVAIToolDefinition definition) => register(
        definition.name,
        definition.handler,
        description: definition.description,
        parameters: definition.parameters,
      );

  bool contains(String name) => _tools.containsKey(name);

  List<String> get names => List<String>.unmodifiable(_tools.keys);

  DVAIToolDefinition? definition(String name) => _tools[name];

  /// Resolves [names] to registered definitions, skipping unknown tools so a
  /// stale tool name cannot fail an otherwise valid agent run.
  List<DVAIToolDefinition> definitions(Iterable<String> names) =>
      List<DVAIToolDefinition>.unmodifiable(<DVAIToolDefinition>[
        for (final name in names)
          if (_tools[name] case final definition?) definition,
      ]);

  Future<DVJsonValue> call(String name, [DVJsonObject input = const {}]) async {
    final tool = _tools[name];
    if (tool == null) {
      throw StateError('No AI tool registered for "$name".');
    }
    return tool.handler(input);
  }

  void clear() {
    _tools.clear();
  }
}

class DVAITranscript {
  final String text;
  final String language;
  final Duration duration;
  final DVJsonObject metadata;

  const DVAITranscript({
    required this.text,
    this.language = 'und',
    this.duration = Duration.zero,
    this.metadata = const <String, DVJsonValue>{},
  });
}

/// How hard a model should think before it answers.
enum DVAIReasoningEffort { low, medium, high }

/// A provider-neutral reasoning setting. Each HTTP adapter maps it to its
/// provider's own request field; where a provider has no such control the
/// setting is not sent. With no setting at all (`null`, the default) nothing
/// is sent and the model's own default applies.
///
/// Thinking tokens are billed as output. For translation and other plain text
/// work, [DVAIReasoning.off] is usually the cheap choice.
sealed class DVAIReasoning {
  const DVAIReasoning._();

  /// No reasoning before the answer.
  const factory DVAIReasoning.off() = DVAIReasoningOff;

  /// Reasoning at a named effort level.
  const factory DVAIReasoning.effort(DVAIReasoningEffort level) =
      DVAIReasoningAtEffort;

  /// Reasoning capped at a token budget. [tokens] must be positive; a request
  /// with a non-positive budget throws [ArgumentError] before it is sent.
  const factory DVAIReasoning.maxTokens(int tokens) = DVAIReasoningBudget;
}

final class DVAIReasoningOff extends DVAIReasoning {
  const DVAIReasoningOff() : super._();

  @override
  bool operator ==(Object other) => other is DVAIReasoningOff;

  @override
  int get hashCode => (DVAIReasoningOff).hashCode;

  @override
  String toString() => 'DVAIReasoning.off()';
}

final class DVAIReasoningAtEffort extends DVAIReasoning {
  final DVAIReasoningEffort level;

  const DVAIReasoningAtEffort(this.level) : super._();

  @override
  bool operator ==(Object other) =>
      other is DVAIReasoningAtEffort && other.level == level;

  @override
  int get hashCode => Object.hash(DVAIReasoningAtEffort, level);

  @override
  String toString() => 'DVAIReasoning.effort(${level.name})';
}

final class DVAIReasoningBudget extends DVAIReasoning {
  final int tokens;

  const DVAIReasoningBudget(this.tokens) : super._();

  @override
  bool operator ==(Object other) =>
      other is DVAIReasoningBudget && other.tokens == tokens;

  @override
  int get hashCode => Object.hash(DVAIReasoningBudget, tokens);

  @override
  String toString() => 'DVAIReasoning.maxTokens($tokens)';
}

class DVAIAgentRequest {
  final String goal;
  final DVJsonObject context;
  final List<String> tools;

  /// Overrides the adapter's reasoning setting for every model turn of this
  /// run. `null` keeps the adapter's.
  final DVAIReasoning? reasoning;

  /// Extra request fields for every model turn of this run; see
  /// [DVHttpAIAdapter.extraBody].
  final DVJsonObject extraBody;

  const DVAIAgentRequest({
    required this.goal,
    this.context = const <String, DVJsonValue>{},
    this.tools = const <String>[],
    this.reasoning,
    this.extraBody = const <String, DVJsonValue>{},
  });
}

class DVAIAgentResult {
  final String output;
  final DVJsonObject data;
  final List<String> usedTools;

  const DVAIAgentResult({
    required this.output,
    this.data = const <String, DVJsonValue>{},
    this.usedTools = const <String>[],
  });
}

abstract class DVAIAdapter {
  Future<String> chat(String prompt, {String provider = 'gemini'});
  Future<List<double>> embed(String text);
  Future<DVJsonObject> structuredOutput(
    String prompt,
    DVJsonObject schema,
  );
  Future<DVAITranscript> transcribe(
    List<int> audioBytes, {
    String mimeType = 'audio/wav',
    String language = 'und',
  });
  Future<DVAIAgentResult> runAgent(DVAIAgentRequest request);
}

/// Deterministic in-process adapter for development and tests. It never reaches
/// the network, so tests cannot accidentally pass because a provider was
/// unreachable.
class LocalDVAIAdapter implements DVAIAdapter {
  const LocalDVAIAdapter();

  @override
  Future<String> chat(String prompt, {String provider = 'gemini'}) async {
    final normalized = prompt.trim();
    return normalized.isEmpty
        ? ''
        : '[$provider] ${normalized.split(RegExp(r'\s+')).take(120).join(' ')}';
  }

  @override
  Future<List<double>> embed(String text) async {
    final buckets = List<double>.filled(16, 0);
    for (var i = 0; i < text.length; i++) {
      buckets[i % buckets.length] += text.codeUnitAt(i) / 65535;
    }
    return buckets;
  }

  @override
  Future<DVJsonObject> structuredOutput(
    String prompt,
    DVJsonObject schema,
  ) async =>
      {
        'prompt': DVJsonString(prompt),
        'schema': DVJsonMap(schema),
        'summary': DVJsonString(await chat(prompt, provider: 'local')),
      };

  @override
  Future<DVAITranscript> transcribe(
    List<int> audioBytes, {
    String mimeType = 'audio/wav',
    String language = 'und',
  }) async {
    final checksum = audioBytes.fold<int>(0, (sum, byte) => sum + byte);
    return DVAITranscript(
      text: 'local transcript ${audioBytes.length} bytes checksum $checksum',
      language: language,
      metadata: <String, DVJsonValue>{
        'mimeType': DVJsonString(mimeType),
        'byteLength': DVJsonNumber(audioBytes.length),
        'checksum': DVJsonNumber(checksum),
      },
    );
  }

  @override
  Future<DVAIAgentResult> runAgent(DVAIAgentRequest request) async {
    final usedTools = <String>[];
    final data = <String, DVJsonValue>{};
    for (final toolName in request.tools) {
      if (!const DVAIToolRegistry().contains(toolName)) continue;
      usedTools.add(toolName);
      data[toolName] = await const DVAIToolRegistry().call(
        toolName,
        request.context,
      );
    }
    final summary = await chat(request.goal, provider: 'local-agent');
    return DVAIAgentResult(
      output: summary,
      data: Map<String, DVJsonValue>.unmodifiable(data),
      usedTools: List<String>.unmodifiable(usedTools),
    );
  }
}

// ---------------------------------------------------------------------------
// HTTP transport
// ---------------------------------------------------------------------------

/// Retained names for the shared HTTP seam, which now lives in
/// `src/http/transport.dart` so mail and other provider adapters share it.
typedef DVAIHttpRequest = DVHttpRequest;
typedef DVAIHttpResponse = DVHttpResponse;
typedef DVAIHttpSend = DVHttpSend;

Future<DVAIHttpResponse> dvSendAIHttpRequest(DVAIHttpRequest request) =>
    dvSendHttpRequest(request);

/// Thrown when a provider rejects a request or returns a payload Dartvel
/// cannot interpret. Provider failures are never swallowed into empty results.
class DVAIProviderException implements Exception {
  final String provider;
  final int? statusCode;
  final String message;
  final String? responseBody;

  const DVAIProviderException(
    this.provider,
    this.message, {
    this.statusCode,
    this.responseBody,
  });

  @override
  String toString() {
    final status = statusCode == null ? '' : ' (HTTP $statusCode)';
    final body = responseBody == null || responseBody!.isEmpty
        ? ''
        : '\nResponse: $responseBody';
    return 'DVAIProviderException[$provider]$status: $message$body';
  }
}

// ---------------------------------------------------------------------------
// Shared provider base
// ---------------------------------------------------------------------------

abstract class DVHttpAIAdapter implements DVAIAdapter {
  final Uri baseUrl;
  final String apiKey;
  final String model;
  final String embeddingModel;
  final String transcriptionModel;
  final int maxOutputTokens;
  final DVAIHttpSend send;

  /// The reasoning setting for every request this adapter makes, unless a call
  /// passes its own. `null` (the default) sends nothing, so the model's own
  /// default applies. See [DVAIReasoning].
  final DVAIReasoning? reasoning;

  /// Request fields Dartvel does not model yet, added to every chat,
  /// structured-output and agent request. They only fill in: a field the
  /// adapter sets itself (model, messages, token limit, tools, the
  /// structured-output format, the reasoning field) is never replaced, and
  /// nested objects are merged key by key. A call's own `extraBody` wins over
  /// this one for the same key.
  final DVJsonObject extraBody;

  const DVHttpAIAdapter({
    required this.baseUrl,
    required this.apiKey,
    required this.model,
    required this.embeddingModel,
    required this.transcriptionModel,
    required this.maxOutputTokens,
    required this.send,
    this.reasoning,
    this.extraBody = const <String, DVJsonValue>{},
  });

  /// Identifier reported in errors and passed through to generated logs.
  String get providerName;

  /// Headers applied to every JSON request for this provider.
  Map<String, String> get authHeaders;

  /// The `provider` argument on [chat] is a caller hint retained for source
  /// compatibility; the configured adapter decides which service is used.
  /// [reasoning] and [extraBody] apply to this call only, over the adapter's.
  @override
  Future<String> chat(
    String prompt, {
    String provider = 'gemini',
    DVAIReasoning? reasoning,
    DVJsonObject extraBody = const <String, DVJsonValue>{},
  });

  /// [reasoning] and [extraBody] apply to this call only, over the adapter's.
  @override
  Future<DVJsonObject> structuredOutput(
    String prompt,
    DVJsonObject schema, {
    DVAIReasoning? reasoning,
    DVJsonObject extraBody = const <String, DVJsonValue>{},
  });

  /// The request fields that carry [reasoning] for this provider. Empty when
  /// the provider has no control for that setting, so nothing is sent.
  Map<String, Object?> reasoningFields(DVAIReasoning reasoning) =>
      const <String, Object?>{};

  /// Adds the reasoning field and the extra fields to a request body the
  /// adapter built. The call's [reasoning] wins over the adapter's; the
  /// call's [extraBody] wins over the adapter's; neither replaces a field
  /// already in [body].
  Map<String, Object?> withRequestOptions(
    Map<String, Object?> body, {
    DVAIReasoning? reasoning,
    DVJsonObject extraBody = const <String, DVJsonValue>{},
  }) {
    final effective = reasoning ?? this.reasoning;
    if (effective is DVAIReasoningBudget && effective.tokens <= 0) {
      throw ArgumentError.value(
        effective.tokens,
        'reasoning',
        'A reasoning token budget must be positive.',
      );
    }
    final merged = Map<String, Object?>.of(body);
    if (effective != null) _fillIn(merged, reasoningFields(effective));
    _fillIn(merged, DVJsonCodec.toJsonObject(extraBody));
    _fillIn(merged, DVJsonCodec.toJsonObject(this.extraBody));
    return merged;
  }

  static void _fillIn(Map<String, Object?> target, Map<String, Object?> source) {
    for (final entry in source.entries) {
      final existing = target[entry.key];
      final incoming = entry.value;
      if (!target.containsKey(entry.key)) {
        target[entry.key] = incoming;
      } else if (existing is Map<String, Object?> &&
          incoming is Map<String, Object?>) {
        final nested = Map<String, Object?>.of(existing);
        _fillIn(nested, incoming);
        target[entry.key] = nested;
      }
    }
  }

  /// Upper bound on model turns in a native tool-calling loop. Reaching it is
  /// an error, not a silent truncation.
  int get maxAgentIterations => 8;

  /// Registered definitions for the tools this request allows.
  List<DVAIToolDefinition> agentTools(DVAIAgentRequest request) =>
      const DVAIToolRegistry().definitions(request.tools);

  String agentPrompt(DVAIAgentRequest request) => request.context.isEmpty
      ? request.goal
      : '${request.goal}\n\nContext:\n'
          '${jsonEncode(DVJsonCodec.toJsonObject(request.context))}';

  /// Runs one registered tool, converting a thrown handler error into a value
  /// the model can read and recover from.
  Future<({DVJsonValue value, bool isError})> invokeAgentTool(
    DVAIToolDefinition tool,
    DVJsonObject input,
  ) async {
    try {
      return (value: await tool.handler(input), isError: false);
    } on Object catch (error) {
      return (value: DVJsonString('$error'), isError: true);
    }
  }

  DVJsonObject decodeToolInput(Object? raw) {
    if (raw is Map<String, Object?>) return DVJsonCodec.fromJsonObject(raw);
    if (raw is String && raw.trim().isNotEmpty) {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, Object?>) {
        return DVJsonCodec.fromJsonObject(decoded);
      }
    }
    return const <String, DVJsonValue>{};
  }

  Never agentDidNotFinish() => throw DVAIProviderException(
        providerName,
        'The agent did not finish within $maxAgentIterations model turns.',
      );

  /// Fallback used when the provider has no native tool calling, or when the
  /// request names no registered tools: run the allowed tools up front and put
  /// their results in the prompt.
  @override
  Future<DVAIAgentResult> runAgent(DVAIAgentRequest request) async {
    const registry = DVAIToolRegistry();
    final usedTools = <String>[];
    final data = <String, DVJsonValue>{};
    for (final toolName in request.tools) {
      if (!registry.contains(toolName)) continue;
      usedTools.add(toolName);
      data[toolName] = await registry.call(toolName, request.context);
    }

    final prompt = StringBuffer(agentPrompt(request));
    if (data.isNotEmpty) {
      prompt
        ..writeln()
        ..writeln()
        ..writeln('Tool results:')
        ..writeln(jsonEncode(DVJsonCodec.toJsonObject(data)));
    }

    return DVAIAgentResult(
      output: await chat(
        prompt.toString(),
        provider: providerName,
        reasoning: request.reasoning,
        extraBody: request.extraBody,
      ),
      data: Map<String, DVJsonValue>.unmodifiable(data),
      usedTools: List<String>.unmodifiable(usedTools),
    );
  }

  // --- request helpers ---------------------------------------------------

  Uri endpoint(String path, [Map<String, String> query = const {}]) {
    final basePath = baseUrl.path.endsWith('/')
        ? baseUrl.path.substring(0, baseUrl.path.length - 1)
        : baseUrl.path;
    return baseUrl.replace(
      path: '$basePath$path',
      queryParameters: query.isEmpty ? null : query,
    );
  }

  Future<Map<String, Object?>> postJson(
    Uri url,
    Map<String, Object?> body,
  ) async {
    final response = await send(
      DVAIHttpRequest(
        url: url,
        headers: <String, String>{
          'content-type': 'application/json',
          ...authHeaders,
        },
        body: utf8.encode(jsonEncode(body)),
      ),
    );
    return decodeJsonResponse(response);
  }

  Map<String, Object?> decodeJsonResponse(DVAIHttpResponse response) {
    if (!response.isSuccess) {
      throw DVAIProviderException(
        providerName,
        'Request was rejected by the provider.',
        statusCode: response.statusCode,
        responseBody: response.body,
      );
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException catch (error) {
      throw DVAIProviderException(
        providerName,
        'Response was not valid JSON: ${error.message}',
        statusCode: response.statusCode,
        responseBody: response.body,
      );
    }
    if (decoded is! Map<String, Object?>) {
      throw DVAIProviderException(
        providerName,
        'Expected a JSON object at the top level of the response.',
        statusCode: response.statusCode,
        responseBody: response.body,
      );
    }
    return decoded;
  }

  // --- payload navigation ------------------------------------------------

  Never malformed(String description, [String? body]) =>
      throw DVAIProviderException(
        providerName,
        'Malformed response: $description.',
        responseBody: body,
      );

  Map<String, Object?> readMap(Map<String, Object?> source, String key) {
    final value = source[key];
    if (value is Map<String, Object?>) return value;
    malformed('"$key" was not a JSON object');
  }

  List<Object?> readList(Map<String, Object?> source, String key) {
    final value = source[key];
    if (value is List<Object?>) return value;
    malformed('"$key" was not a JSON array');
  }

  String readString(Map<String, Object?> source, String key) {
    final value = source[key];
    if (value is String) return value;
    malformed('"$key" was not a string');
  }

  List<double> readDoubles(List<Object?> source, String description) {
    final values = <double>[];
    for (final entry in source) {
      if (entry is! num) {
        malformed('$description contained a non-numeric entry');
      }
      values.add(entry.toDouble());
    }
    return List<double>.unmodifiable(values);
  }

  /// Providers return structured output as a JSON document inside a text
  /// field; this parses that document into Dartvel's typed value tree.
  DVJsonObject parseStructuredText(String text) {
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException catch (error) {
      throw DVAIProviderException(
        providerName,
        'Structured output was not valid JSON: ${error.message}',
        responseBody: text,
      );
    }
    if (decoded is! Map<String, Object?>) {
      throw DVAIProviderException(
        providerName,
        'Structured output must be a JSON object.',
        responseBody: text,
      );
    }
    return DVJsonCodec.fromJsonObject(decoded);
  }

  Never unsupported(String capability) => throw UnsupportedError(
        '$providerName does not provide $capability. Configure a different '
        'DVAIAdapter for that capability.',
      );
}

// ---------------------------------------------------------------------------
// Multipart helper (audio transcription uploads)
// ---------------------------------------------------------------------------

String dvAudioFileNameFor(String mimeType) {
  final subtype = mimeType.split('/').last.split(';').first.trim();
  return switch (subtype) {
    'mpeg' || 'mp3' => 'audio.mp3',
    'mp4' || 'm4a' || 'x-m4a' => 'audio.m4a',
    'ogg' || 'opus' => 'audio.ogg',
    'webm' => 'audio.webm',
    'flac' || 'x-flac' => 'audio.flac',
    _ => 'audio.wav',
  };
}

// ---------------------------------------------------------------------------
// Anthropic (Claude)
// ---------------------------------------------------------------------------

/// Talks to the Anthropic Messages API (`POST /v1/messages`).
class AnthropicDVAIAdapter extends DVHttpAIAdapter {
  static const String defaultModel = 'claude-opus-5';
  static const String apiVersion = '2023-06-01';

  final String version;

  AnthropicDVAIAdapter({
    required super.apiKey,
    super.model = defaultModel,
    super.maxOutputTokens = 16000,
    this.version = apiVersion,
    Uri? baseUrl,
    super.send = dvSendAIHttpRequest,
    super.reasoning,
    super.extraBody,
  }) : super(
          baseUrl: baseUrl ?? Uri.https('api.anthropic.com'),
          embeddingModel: '',
          transcriptionModel: '',
        );

  @override
  String get providerName => 'anthropic';

  @override
  Map<String, String> get authHeaders => <String, String>{
        'x-api-key': apiKey,
        'anthropic-version': version,
      };

  /// Off is `thinking: {type: disabled}`, effort is `output_config.effort`,
  /// a budget is extended thinking's `budget_tokens`. Models with always-on
  /// adaptive thinking refuse `disabled`; use a low effort there.
  @override
  Map<String, Object?> reasoningFields(DVAIReasoning reasoning) =>
      switch (reasoning) {
        DVAIReasoningOff() => <String, Object?>{
            'thinking': <String, Object?>{'type': 'disabled'},
          },
        DVAIReasoningAtEffort(:final level) => <String, Object?>{
            'output_config': <String, Object?>{'effort': level.name},
          },
        DVAIReasoningBudget(:final tokens) => <String, Object?>{
            'thinking': <String, Object?>{
              'type': 'enabled',
              'budget_tokens': tokens,
            },
          },
      };

  @override
  Future<String> chat(
    String prompt, {
    String provider = 'gemini',
    DVAIReasoning? reasoning,
    DVJsonObject extraBody = const <String, DVJsonValue>{},
  }) async {
    final payload = await postJson(
      endpoint('/v1/messages'),
      withRequestOptions(
        _messagesBody(prompt),
        reasoning: reasoning,
        extraBody: extraBody,
      ),
    );
    return _firstTextBlock(payload);
  }

  @override
  Future<DVJsonObject> structuredOutput(
    String prompt,
    DVJsonObject schema, {
    DVAIReasoning? reasoning,
    DVJsonObject extraBody = const <String, DVJsonValue>{},
  }) async {
    final payload = await postJson(
      endpoint('/v1/messages'),
      withRequestOptions(
        <String, Object?>{
          ..._messagesBody(prompt),
          'output_config': <String, Object?>{
            'format': <String, Object?>{
              'type': 'json_schema',
              'schema': DVJsonCodec.toJsonObject(schema),
            },
          },
        },
        reasoning: reasoning,
        extraBody: extraBody,
      ),
    );
    return parseStructuredText(_firstTextBlock(payload));
  }

  @override
  Future<List<double>> embed(String text) async =>
      unsupported('an embeddings endpoint');

  @override
  Future<DVAITranscript> transcribe(
    List<int> audioBytes, {
    String mimeType = 'audio/wav',
    String language = 'und',
  }) async =>
      unsupported('an audio transcription endpoint');

  /// Native Messages API tool-use loop: the model decides which tools to call
  /// and when to stop. Falls back to the prompt-based run when the request
  /// names no registered tools.
  @override
  Future<DVAIAgentResult> runAgent(DVAIAgentRequest request) async {
    final tools = agentTools(request);
    if (tools.isEmpty) return super.runAgent(request);

    final messages = <Object?>[
      <String, Object?>{'role': 'user', 'content': agentPrompt(request)},
    ];
    final usedTools = <String>[];
    final data = <String, DVJsonValue>{};

    for (var turn = 0; turn < maxAgentIterations; turn++) {
      final payload = await postJson(
        endpoint('/v1/messages'),
        withRequestOptions(
          <String, Object?>{
            'model': model,
            'max_tokens': maxOutputTokens,
            'messages': messages,
            'tools': <Object?>[
              for (final tool in tools)
                <String, Object?>{
                  'name': tool.name,
                  'description': tool.description,
                  'input_schema': tool.jsonSchema,
                },
            ],
          },
          reasoning: request.reasoning,
          extraBody: request.extraBody,
        ),
      );

      if (payload['stop_reason'] == 'refusal') {
        throw DVAIProviderException(
          providerName,
          'The request was declined by Anthropic safety classifiers.',
          responseBody: jsonEncode(payload),
        );
      }

      final content = readList(payload, 'content');
      if (payload['stop_reason'] != 'tool_use') {
        return DVAIAgentResult(
          output: _joinTextBlocks(content),
          data: Map<String, DVJsonValue>.unmodifiable(data),
          usedTools: List<String>.unmodifiable(usedTools),
        );
      }

      messages.add(<String, Object?>{'role': 'assistant', 'content': content});

      final results = <Object?>[];
      for (final block in content) {
        if (block is! Map<String, Object?> || block['type'] != 'tool_use') {
          continue;
        }
        final name = readString(block, 'name');
        final tool = tools.where((entry) => entry.name == name).firstOrNull;
        if (tool == null) {
          results.add(<String, Object?>{
            'type': 'tool_result',
            'tool_use_id': readString(block, 'id'),
            'content': 'No tool named "$name" is available.',
            'is_error': true,
          });
          continue;
        }
        final outcome =
            await invokeAgentTool(tool, decodeToolInput(block['input']));
        if (!outcome.isError) {
          usedTools.add(name);
          data[name] = outcome.value;
        }
        results.add(<String, Object?>{
          'type': 'tool_result',
          'tool_use_id': readString(block, 'id'),
          'content': jsonEncode(DVJsonCodec.toJson(outcome.value)),
          if (outcome.isError) 'is_error': true,
        });
      }
      messages.add(<String, Object?>{'role': 'user', 'content': results});
    }

    agentDidNotFinish();
  }

  String _joinTextBlocks(List<Object?> content) {
    final buffer = StringBuffer();
    for (final block in content) {
      if (block is Map<String, Object?> && block['type'] == 'text') {
        buffer.write(block['text'] as String? ?? '');
      }
    }
    return buffer.toString();
  }

  Map<String, Object?> _messagesBody(String prompt) => <String, Object?>{
        'model': model,
        'max_tokens': maxOutputTokens,
        'messages': <Object?>[
          <String, Object?>{'role': 'user', 'content': prompt},
        ],
      };

  String _firstTextBlock(Map<String, Object?> payload) {
    final stopReason = payload['stop_reason'];
    if (stopReason == 'refusal') {
      throw DVAIProviderException(
        providerName,
        'The request was declined by Anthropic safety classifiers.',
        responseBody: jsonEncode(payload),
      );
    }
    for (final block in readList(payload, 'content')) {
      if (block is Map<String, Object?> && block['type'] == 'text') {
        return readString(block, 'text');
      }
    }
    malformed('no text block was present in "content"', jsonEncode(payload));
  }
}

// ---------------------------------------------------------------------------
// OpenAI and OpenAI-compatible services
// ---------------------------------------------------------------------------

/// Talks to the OpenAI REST API. [OpenRouterDVAIAdapter] reuses this wire
/// format against a different host.
class OpenAIDVAIAdapter extends DVHttpAIAdapter {
  static const String defaultModel = 'gpt-4.1';
  static const String defaultEmbeddingModel = 'text-embedding-3-small';
  static const String defaultTranscriptionModel = 'whisper-1';

  final Map<String, String> extraHeaders;

  OpenAIDVAIAdapter({
    required super.apiKey,
    super.model = defaultModel,
    super.embeddingModel = defaultEmbeddingModel,
    super.transcriptionModel = defaultTranscriptionModel,
    super.maxOutputTokens = 4096,
    Uri? baseUrl,
    this.extraHeaders = const <String, String>{},
    super.send = dvSendAIHttpRequest,
    super.reasoning,
    super.extraBody,
  }) : super(baseUrl: baseUrl ?? Uri.https('api.openai.com'));

  @override
  String get providerName => 'openai';

  @override
  Map<String, String> get authHeaders => <String, String>{
        'authorization': 'Bearer $apiKey',
        ...extraHeaders,
      };

  /// Off is `reasoning_effort: none`, effort is `reasoning_effort: <level>`.
  /// OpenAI has no reasoning token budget, so a budget is not sent.
  @override
  Map<String, Object?> reasoningFields(DVAIReasoning reasoning) =>
      switch (reasoning) {
        DVAIReasoningOff() => const <String, Object?>{
            'reasoning_effort': 'none',
          },
        DVAIReasoningAtEffort(:final level) => <String, Object?>{
            'reasoning_effort': level.name,
          },
        DVAIReasoningBudget() => const <String, Object?>{},
      };

  @override
  Future<String> chat(
    String prompt, {
    String provider = 'gemini',
    DVAIReasoning? reasoning,
    DVJsonObject extraBody = const <String, DVJsonValue>{},
  }) async {
    final payload = await postJson(
      endpoint('/v1/chat/completions'),
      withRequestOptions(
        _completionsBody(prompt),
        reasoning: reasoning,
        extraBody: extraBody,
      ),
    );
    return _firstChoiceContent(payload);
  }

  @override
  Future<DVJsonObject> structuredOutput(
    String prompt,
    DVJsonObject schema, {
    DVAIReasoning? reasoning,
    DVJsonObject extraBody = const <String, DVJsonValue>{},
  }) async {
    final payload = await postJson(
      endpoint('/v1/chat/completions'),
      withRequestOptions(
        <String, Object?>{
          ..._completionsBody(prompt),
          'response_format': <String, Object?>{
            'type': 'json_schema',
            'json_schema': <String, Object?>{
              'name': 'dartvel_structured_output',
              'strict': true,
              'schema': DVJsonCodec.toJsonObject(schema),
            },
          },
        },
        reasoning: reasoning,
        extraBody: extraBody,
      ),
    );
    return parseStructuredText(_firstChoiceContent(payload));
  }

  @override
  Future<List<double>> embed(String text) async {
    if (embeddingModel.isEmpty) unsupported('an embeddings endpoint');
    final payload = await postJson(
      endpoint('/v1/embeddings'),
      <String, Object?>{'model': embeddingModel, 'input': text},
    );
    final data = readList(payload, 'data');
    if (data.isEmpty) malformed('"data" was empty', jsonEncode(payload));
    final first = data.first;
    if (first is! Map<String, Object?>) {
      malformed('"data[0]" was not a JSON object', jsonEncode(payload));
    }
    return readDoubles(readList(first, 'embedding'), '"data[0].embedding"');
  }

  @override
  Future<DVAITranscript> transcribe(
    List<int> audioBytes, {
    String mimeType = 'audio/wav',
    String language = 'und',
  }) async {
    if (transcriptionModel.isEmpty) unsupported('a transcription endpoint');
    final boundary = dvGenerateMultipartBoundary();
    final response = await send(
      DVAIHttpRequest(
        url: endpoint('/v1/audio/transcriptions'),
        headers: <String, String>{
          'content-type': 'multipart/form-data; boundary=$boundary',
          ...authHeaders,
        },
        body: dvEncodeMultipartBody(
          boundary: boundary,
          fields: <String, String>{
            'model': transcriptionModel,
            if (language != 'und') 'language': language,
          },
          fileField: 'file',
          fileName: dvAudioFileNameFor(mimeType),
          fileContentType: mimeType,
          fileBytes: audioBytes,
        ),
      ),
    );
    final payload = decodeJsonResponse(response);
    return DVAITranscript(
      text: readString(payload, 'text'),
      language: language,
      metadata: <String, DVJsonValue>{
        'model': DVJsonString(transcriptionModel),
        'mimeType': DVJsonString(mimeType),
        'byteLength': DVJsonNumber(audioBytes.length),
      },
    );
  }

  /// Native chat-completions tool-calling loop. Falls back to the
  /// prompt-based run when the request names no registered tools.
  @override
  Future<DVAIAgentResult> runAgent(DVAIAgentRequest request) async {
    final tools = agentTools(request);
    if (tools.isEmpty) return super.runAgent(request);

    final messages = <Object?>[
      <String, Object?>{'role': 'user', 'content': agentPrompt(request)},
    ];
    final usedTools = <String>[];
    final data = <String, DVJsonValue>{};

    for (var turn = 0; turn < maxAgentIterations; turn++) {
      final payload = await postJson(
        endpoint('/v1/chat/completions'),
        withRequestOptions(
          <String, Object?>{
            'model': model,
            'max_completion_tokens': maxOutputTokens,
            'messages': messages,
            'tools': <Object?>[
              for (final tool in tools)
                <String, Object?>{
                  'type': 'function',
                  'function': <String, Object?>{
                    'name': tool.name,
                    'description': tool.description,
                    'parameters': tool.jsonSchema,
                  },
                },
            ],
          },
          reasoning: request.reasoning,
          extraBody: request.extraBody,
        ),
      );

      final choices = readList(payload, 'choices');
      if (choices.isEmpty) {
        malformed('"choices" was empty', jsonEncode(payload));
      }
      final choice = choices.first;
      if (choice is! Map<String, Object?>) {
        malformed('"choices[0]" was not a JSON object', jsonEncode(payload));
      }
      final message = readMap(choice, 'message');
      final calls = message['tool_calls'];

      if (calls is! List<Object?> || calls.isEmpty) {
        return DVAIAgentResult(
          output: message['content'] as String? ?? '',
          data: Map<String, DVJsonValue>.unmodifiable(data),
          usedTools: List<String>.unmodifiable(usedTools),
        );
      }

      messages.add(message);
      for (final call in calls) {
        if (call is! Map<String, Object?>) continue;
        final id = readString(call, 'id');
        final function = readMap(call, 'function');
        final name = readString(function, 'name');
        final tool = tools.where((entry) => entry.name == name).firstOrNull;
        if (tool == null) {
          messages.add(<String, Object?>{
            'role': 'tool',
            'tool_call_id': id,
            'content': 'No tool named "$name" is available.',
          });
          continue;
        }
        final outcome =
            await invokeAgentTool(tool, decodeToolInput(function['arguments']));
        if (!outcome.isError) {
          usedTools.add(name);
          data[name] = outcome.value;
        }
        messages.add(<String, Object?>{
          'role': 'tool',
          'tool_call_id': id,
          'content': jsonEncode(DVJsonCodec.toJson(outcome.value)),
        });
      }
    }

    agentDidNotFinish();
  }

  Map<String, Object?> _completionsBody(String prompt) => <String, Object?>{
        'model': model,
        'max_completion_tokens': maxOutputTokens,
        'messages': <Object?>[
          <String, Object?>{'role': 'user', 'content': prompt},
        ],
      };

  String _firstChoiceContent(Map<String, Object?> payload) {
    final choices = readList(payload, 'choices');
    if (choices.isEmpty) malformed('"choices" was empty', jsonEncode(payload));
    final first = choices.first;
    if (first is! Map<String, Object?>) {
      malformed('"choices[0]" was not a JSON object', jsonEncode(payload));
    }
    return readString(readMap(first, 'message'), 'content');
  }
}

/// OpenRouter exposes the OpenAI chat-completions wire format under its own
/// host. It does not serve embeddings or transcription.
class OpenRouterDVAIAdapter extends OpenAIDVAIAdapter {
  OpenRouterDVAIAdapter({
    required super.apiKey,
    super.model = 'anthropic/claude-opus-5',
    super.maxOutputTokens,
    Uri? baseUrl,
    super.extraHeaders,
    super.send,
    super.reasoning,
    super.extraBody,
  }) : super(
          baseUrl: baseUrl ?? Uri.https('openrouter.ai', '/api'),
          embeddingModel: '',
          transcriptionModel: '',
        );

  @override
  String get providerName => 'openrouter';

  /// OpenRouter's unified `reasoning` object: `{enabled: false}`,
  /// `{effort: <level>}` or `{max_tokens: n}`.
  @override
  Map<String, Object?> reasoningFields(DVAIReasoning reasoning) =>
      <String, Object?>{
        'reasoning': switch (reasoning) {
          DVAIReasoningOff() => <String, Object?>{'enabled': false},
          DVAIReasoningAtEffort(:final level) => <String, Object?>{
              'effort': level.name,
            },
          DVAIReasoningBudget(:final tokens) => <String, Object?>{
              'max_tokens': tokens,
            },
        },
      };
}

// ---------------------------------------------------------------------------
// Google Gemini
// ---------------------------------------------------------------------------

/// Talks to the Gemini generative-language REST API.
class GeminiDVAIAdapter extends DVHttpAIAdapter {
  static const String defaultModel = 'gemini-2.5-flash';
  static const String defaultEmbeddingModel = 'text-embedding-004';

  final String apiVersion;

  GeminiDVAIAdapter({
    required super.apiKey,
    super.model = defaultModel,
    super.embeddingModel = defaultEmbeddingModel,
    super.transcriptionModel = defaultModel,
    super.maxOutputTokens = 4096,
    this.apiVersion = 'v1beta',
    Uri? baseUrl,
    super.send = dvSendAIHttpRequest,
    super.reasoning,
    super.extraBody,
  }) : super(
          baseUrl: baseUrl ?? Uri.https('generativelanguage.googleapis.com'),
        );

  @override
  String get providerName => 'gemini';

  @override
  Map<String, String> get authHeaders => <String, String>{
        'x-goog-api-key': apiKey,
      };

  /// `generationConfig.thinkingConfig`: off is `thinkingBudget: 0`, effort
  /// is `thinkingLevel` (Gemini 3 and later), a budget is `thinkingBudget`
  /// (Gemini 2.5). A model that cannot honour the value answers with an error.
  @override
  Map<String, Object?> reasoningFields(DVAIReasoning reasoning) =>
      <String, Object?>{
        'generationConfig': <String, Object?>{
          'thinkingConfig': switch (reasoning) {
            DVAIReasoningOff() => <String, Object?>{'thinkingBudget': 0},
            DVAIReasoningAtEffort(:final level) => <String, Object?>{
                'thinkingLevel': level.name.toUpperCase(),
              },
            DVAIReasoningBudget(:final tokens) => <String, Object?>{
                'thinkingBudget': tokens,
              },
          },
        },
      };

  @override
  Future<String> chat(
    String prompt, {
    String provider = 'gemini',
    DVAIReasoning? reasoning,
    DVJsonObject extraBody = const <String, DVJsonValue>{},
  }) async {
    final payload = await postJson(
      _generateContent(model),
      withRequestOptions(
        <String, Object?>{
          'contents': _textContents(prompt),
          'generationConfig': <String, Object?>{
            'maxOutputTokens': maxOutputTokens,
          },
        },
        reasoning: reasoning,
        extraBody: extraBody,
      ),
    );
    return _firstCandidateText(payload);
  }

  @override
  Future<DVJsonObject> structuredOutput(
    String prompt,
    DVJsonObject schema, {
    DVAIReasoning? reasoning,
    DVJsonObject extraBody = const <String, DVJsonValue>{},
  }) async {
    final payload = await postJson(
      _generateContent(model),
      withRequestOptions(
        <String, Object?>{
          'contents': _textContents(prompt),
          'generationConfig': <String, Object?>{
            'maxOutputTokens': maxOutputTokens,
            'responseMimeType': 'application/json',
            'responseSchema': DVJsonCodec.toJsonObject(schema),
          },
        },
        reasoning: reasoning,
        extraBody: extraBody,
      ),
    );
    return parseStructuredText(_firstCandidateText(payload));
  }

  @override
  Future<List<double>> embed(String text) async {
    final payload = await postJson(
      endpoint('/$apiVersion/models/$embeddingModel:embedContent'),
      <String, Object?>{
        'model': 'models/$embeddingModel',
        'content': <String, Object?>{
          'parts': <Object?>[
            <String, Object?>{'text': text},
          ],
        },
      },
    );
    return readDoubles(
      readList(readMap(payload, 'embedding'), 'values'),
      '"embedding.values"',
    );
  }

  @override
  Future<DVAITranscript> transcribe(
    List<int> audioBytes, {
    String mimeType = 'audio/wav',
    String language = 'und',
  }) async {
    final payload = await postJson(
      _generateContent(transcriptionModel),
      <String, Object?>{
        'contents': <Object?>[
          <String, Object?>{
            'parts': <Object?>[
              <String, Object?>{
                'inline_data': <String, Object?>{
                  'mime_type': mimeType,
                  'data': base64Encode(audioBytes),
                },
              },
              <String, Object?>{
                'text': language == 'und'
                    ? 'Transcribe this audio. Reply with the transcript only.'
                    : 'Transcribe this audio in $language. Reply with the '
                        'transcript only.',
              },
            ],
          },
        ],
      },
    );
    return DVAITranscript(
      text: _firstCandidateText(payload),
      language: language,
      metadata: <String, DVJsonValue>{
        'model': DVJsonString(transcriptionModel),
        'mimeType': DVJsonString(mimeType),
        'byteLength': DVJsonNumber(audioBytes.length),
      },
    );
  }

  Uri _generateContent(String target) =>
      endpoint('/$apiVersion/models/$target:generateContent');

  List<Object?> _textContents(String prompt) => <Object?>[
        <String, Object?>{
          'parts': <Object?>[
            <String, Object?>{'text': prompt},
          ],
        },
      ];

  String _firstCandidateText(Map<String, Object?> payload) {
    final candidates = readList(payload, 'candidates');
    if (candidates.isEmpty) {
      malformed('"candidates" was empty', jsonEncode(payload));
    }
    final first = candidates.first;
    if (first is! Map<String, Object?>) {
      malformed('"candidates[0]" was not a JSON object', jsonEncode(payload));
    }
    final parts = readList(readMap(first, 'content'), 'parts');
    final buffer = StringBuffer();
    for (final part in parts) {
      if (part is Map<String, Object?> && part['text'] is String) {
        buffer.write(part['text'] as String);
      }
    }
    if (buffer.isEmpty) {
      malformed(
          'no text parts were present in the candidate', jsonEncode(payload));
    }
    return buffer.toString();
  }
}

// ---------------------------------------------------------------------------
// Ollama / local Llama runtimes
// ---------------------------------------------------------------------------

/// Talks to a local Ollama runtime. The API key is optional and only sent when
/// the runtime is fronted by an authenticating proxy.
class OllamaDVAIAdapter extends DVHttpAIAdapter {
  static const String defaultModel = 'llama3.2';
  static const String defaultEmbeddingModel = 'nomic-embed-text';

  OllamaDVAIAdapter({
    super.apiKey = '',
    super.model = defaultModel,
    super.embeddingModel = defaultEmbeddingModel,
    super.maxOutputTokens = 4096,
    Uri? baseUrl,
    super.send = dvSendAIHttpRequest,
    super.reasoning,
    super.extraBody,
  }) : super(
          baseUrl: baseUrl ?? Uri.parse('http://localhost:11434'),
          transcriptionModel: '',
        );

  @override
  String get providerName => 'ollama';

  @override
  Map<String, String> get authHeaders => apiKey.isEmpty
      ? const <String, String>{}
      : <String, String>{'authorization': 'Bearer $apiKey'};

  /// Ollama's `think`: `false` for off, the level name for an effort (only
  /// some models, such as gpt-oss, take a level). Ollama has no token budget,
  /// so a budget is not sent.
  @override
  Map<String, Object?> reasoningFields(DVAIReasoning reasoning) =>
      switch (reasoning) {
        DVAIReasoningOff() => const <String, Object?>{'think': false},
        DVAIReasoningAtEffort(:final level) => <String, Object?>{
            'think': level.name,
          },
        DVAIReasoningBudget() => const <String, Object?>{},
      };

  @override
  Future<String> chat(
    String prompt, {
    String provider = 'gemini',
    DVAIReasoning? reasoning,
    DVJsonObject extraBody = const <String, DVJsonValue>{},
  }) async {
    final payload = await postJson(
      endpoint('/api/chat'),
      withRequestOptions(
        _chatBody(prompt),
        reasoning: reasoning,
        extraBody: extraBody,
      ),
    );
    return readString(readMap(payload, 'message'), 'content');
  }

  @override
  Future<DVJsonObject> structuredOutput(
    String prompt,
    DVJsonObject schema, {
    DVAIReasoning? reasoning,
    DVJsonObject extraBody = const <String, DVJsonValue>{},
  }) async {
    final payload = await postJson(
      endpoint('/api/chat'),
      withRequestOptions(
        <String, Object?>{
          ..._chatBody(prompt),
          'format': DVJsonCodec.toJsonObject(schema),
        },
        reasoning: reasoning,
        extraBody: extraBody,
      ),
    );
    return parseStructuredText(
      readString(readMap(payload, 'message'), 'content'),
    );
  }

  @override
  Future<List<double>> embed(String text) async {
    final payload = await postJson(
      endpoint('/api/embed'),
      <String, Object?>{'model': embeddingModel, 'input': text},
    );
    final embeddings = readList(payload, 'embeddings');
    if (embeddings.isEmpty) {
      malformed('"embeddings" was empty', jsonEncode(payload));
    }
    final first = embeddings.first;
    if (first is! List<Object?>) {
      malformed('"embeddings[0]" was not a JSON array', jsonEncode(payload));
    }
    return readDoubles(first, '"embeddings[0]"');
  }

  @override
  Future<DVAITranscript> transcribe(
    List<int> audioBytes, {
    String mimeType = 'audio/wav',
    String language = 'und',
  }) async =>
      unsupported('an audio transcription endpoint');

  Map<String, Object?> _chatBody(String prompt) => <String, Object?>{
        'model': model,
        'stream': false,
        'options': <String, Object?>{'num_predict': maxOutputTokens},
        'messages': <Object?>[
          <String, Object?>{'role': 'user', 'content': prompt},
        ],
      };
}
