import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

/// Records every request body and answers with a scripted payload, so the
/// reasoning and extra-body wiring is checked on the wire, not on the object.
class _Wire {
  final List<Map<String, Object?>> bodies = <Map<String, Object?>>[];
  final List<Object?> _payloads;

  _Wire(List<Object?> payloads) : _payloads = List<Object?>.of(payloads);

  factory _Wire.repeat(Object? payload, {int times = 4}) =>
      _Wire(List<Object?>.filled(times, payload));

  Map<String, Object?> get body {
    expect(bodies, hasLength(1));
    return bodies.single;
  }

  Future<DVAIHttpResponse> send(DVAIHttpRequest request) async {
    bodies.add(jsonDecode(utf8.decode(request.body)) as Map<String, Object?>);
    if (_payloads.isEmpty) throw StateError('No scripted response left.');
    return DVAIHttpResponse(
      statusCode: 200,
      body: jsonEncode(_payloads.removeAt(0)),
    );
  }
}

const Map<String, Object?> _chatCompletion = <String, Object?>{
  'choices': <Object?>[
    <String, Object?>{
      'message': <String, Object?>{'role': 'assistant', 'content': 'ok'},
    },
  ],
};

const Map<String, Object?> _structuredCompletion = <String, Object?>{
  'choices': <Object?>[
    <String, Object?>{
      'message': <String, Object?>{'content': '{"answer":"ok"}'},
    },
  ],
};

const Map<String, Object?> _anthropicMessage = <String, Object?>{
  'stop_reason': 'end_turn',
  'content': <Object?>[
    <String, Object?>{'type': 'text', 'text': '{"answer":"ok"}'},
  ],
};

const Map<String, Object?> _geminiCandidate = <String, Object?>{
  'candidates': <Object?>[
    <String, Object?>{
      'content': <String, Object?>{
        'parts': <Object?>[
          <String, Object?>{'text': '{"answer":"ok"}'},
        ],
      },
    },
  ],
};

const Map<String, Object?> _ollamaMessage = <String, Object?>{
  'message': <String, Object?>{'role': 'assistant', 'content': '{"a":1}'},
};

const DVJsonObject _schema = <String, DVJsonValue>{
  'type': DVJsonString('object'),
};

void main() {
  group('OpenRouter reasoning', () {
    test('sends no reasoning field unless one is set (provider default)',
        () async {
      final wire = _Wire.repeat(_chatCompletion);
      final adapter = OpenRouterDVAIAdapter(apiKey: 'k', send: wire.send);

      await adapter.chat('hi');

      expect(wire.body.containsKey('reasoning'), isFalse);
    });

    test('off maps to reasoning.enabled = false', () async {
      final wire = _Wire.repeat(_chatCompletion);
      final adapter = OpenRouterDVAIAdapter(
        apiKey: 'k',
        model: 'deepseek/deepseek-v4.1-flash',
        reasoning: const DVAIReasoning.off(),
        send: wire.send,
      );

      await adapter.chat('Translate to Pidgin: good morning');

      expect(wire.body['reasoning'], <String, Object?>{'enabled': false});
      expect(wire.body['model'], 'deepseek/deepseek-v4.1-flash');
    });

    test('effort maps to reasoning.effort', () async {
      final wire = _Wire.repeat(_chatCompletion);
      final adapter = OpenRouterDVAIAdapter(
        apiKey: 'k',
        reasoning: const DVAIReasoning.effort(DVAIReasoningEffort.low),
        send: wire.send,
      );

      await adapter.chat('hi');

      expect(wire.body['reasoning'], <String, Object?>{'effort': 'low'});
    });

    test('maxTokens maps to reasoning.max_tokens', () async {
      final wire = _Wire.repeat(_chatCompletion);
      final adapter = OpenRouterDVAIAdapter(
        apiKey: 'k',
        reasoning: const DVAIReasoning.maxTokens(512),
        send: wire.send,
      );

      await adapter.chat('hi');

      expect(wire.body['reasoning'], <String, Object?>{'max_tokens': 512});
    });

    test('structured output carries the reasoning field too', () async {
      final wire = _Wire.repeat(_structuredCompletion);
      final adapter = OpenRouterDVAIAdapter(
        apiKey: 'k',
        reasoning: const DVAIReasoning.off(),
        send: wire.send,
      );

      await adapter.structuredOutput('hi', _schema);

      expect(wire.body['reasoning'], <String, Object?>{'enabled': false});
      expect(wire.body.containsKey('response_format'), isTrue);
    });

    test('a non-positive budget is rejected before anything is sent',
        () async {
      final wire = _Wire.repeat(_chatCompletion);
      final adapter = OpenRouterDVAIAdapter(apiKey: 'k', send: wire.send);

      await expectLater(
        adapter.chat('hi', reasoning: const DVAIReasoning.maxTokens(0)),
        throwsArgumentError,
      );
      expect(wire.bodies, isEmpty);
    });
  });

  group('per-request reasoning', () {
    test('a request setting overrides the adapter setting', () async {
      final wire = _Wire.repeat(_chatCompletion);
      final adapter = OpenRouterDVAIAdapter(
        apiKey: 'k',
        reasoning: const DVAIReasoning.off(),
        send: wire.send,
      );

      await adapter.chat(
        'hard question',
        reasoning: const DVAIReasoning.effort(DVAIReasoningEffort.high),
      );
      await adapter.chat('easy question');

      expect(wire.bodies[0]['reasoning'], <String, Object?>{'effort': 'high'});
      expect(wire.bodies[1]['reasoning'], <String, Object?>{'enabled': false});
    });

    test('an agent request carries its own reasoning to the tool loop',
        () async {
      const DVAIToolRegistry().clear();
      const DVAIToolRegistry().register(
        'getWeather',
        (input) => const DVJsonString('sunny'),
      );
      addTearDown(const DVAIToolRegistry().clear);
      final wire = _Wire(<Object?>[
        <String, Object?>{
          'choices': <Object?>[
            <String, Object?>{
              'message': <String, Object?>{
                'role': 'assistant',
                'content': null,
                'tool_calls': <Object?>[
                  <String, Object?>{
                    'id': 'call_1',
                    'type': 'function',
                    'function': <String, Object?>{
                      'name': 'getWeather',
                      'arguments': '{}',
                    },
                  },
                ],
              },
            },
          ],
        },
        _chatCompletion,
      ]);
      final adapter = OpenRouterDVAIAdapter(
        apiKey: 'k',
        reasoning: const DVAIReasoning.effort(DVAIReasoningEffort.high),
        send: wire.send,
      );

      await adapter.runAgent(
        const DVAIAgentRequest(
          goal: 'Weather?',
          tools: <String>['getWeather'],
          reasoning: DVAIReasoning.off(),
          extraBody: <String, DVJsonValue>{'temperature': DVJsonNumber(0)},
        ),
      );

      expect(wire.bodies, hasLength(2));
      for (final body in wire.bodies) {
        expect(body['reasoning'], <String, Object?>{'enabled': false});
        expect(body['temperature'], 0);
        expect(body.containsKey('tools'), isTrue);
      }
    });

    test('the prompt-based agent run passes reasoning through to chat',
        () async {
      final wire = _Wire.repeat(_chatCompletion);
      final adapter = OpenRouterDVAIAdapter(apiKey: 'k', send: wire.send);

      await adapter.runAgent(
        const DVAIAgentRequest(
          goal: 'Summarise',
          reasoning: DVAIReasoning.maxTokens(64),
        ),
      );

      expect(wire.body['reasoning'], <String, Object?>{'max_tokens': 64});
    });
  });

  group('extraBody', () {
    test('adds fields without clobbering the ones the adapter requires',
        () async {
      final wire = _Wire.repeat(_chatCompletion);
      final adapter = OpenRouterDVAIAdapter(
        apiKey: 'k',
        model: 'deepseek/deepseek-v4.1-flash',
        maxOutputTokens: 300,
        extraBody: const <String, DVJsonValue>{
          'model': DVJsonString('someone/else'),
          'messages': DVJsonList(<DVJsonValue>[]),
          'max_completion_tokens': DVJsonNumber(99999),
          'temperature': DVJsonNumber(0.2),
          'provider': DVJsonMap(<String, DVJsonValue>{
            'sort': DVJsonString('price'),
          }),
        },
        send: wire.send,
      );

      await adapter.chat('hi');

      final body = wire.body;
      expect(body['model'], 'deepseek/deepseek-v4.1-flash');
      expect(body['max_completion_tokens'], 300);
      expect(body['messages'], hasLength(1));
      expect(body['temperature'], 0.2);
      expect(body['provider'], <String, Object?>{'sort': 'price'});
    });

    test('request extraBody wins over adapter extraBody for the same key',
        () async {
      final wire = _Wire.repeat(_chatCompletion);
      final adapter = OpenRouterDVAIAdapter(
        apiKey: 'k',
        extraBody: const <String, DVJsonValue>{
          'temperature': DVJsonNumber(0.9),
          'top_p': DVJsonNumber(0.5),
        },
        send: wire.send,
      );

      await adapter.chat(
        'hi',
        extraBody: const <String, DVJsonValue>{
          'temperature': DVJsonNumber(0.1),
        },
      );

      expect(wire.body['temperature'], 0.1);
      expect(wire.body['top_p'], 0.5);
    });

    test('merges into nested objects the adapter builds', () async {
      final wire = _Wire.repeat(_chatCompletion);
      final adapter = OpenRouterDVAIAdapter(
        apiKey: 'k',
        reasoning: const DVAIReasoning.off(),
        send: wire.send,
      );

      await adapter.chat(
        'hi',
        extraBody: const <String, DVJsonValue>{
          'reasoning': DVJsonMap(<String, DVJsonValue>{
            'enabled': DVJsonBool(true),
            'exclude': DVJsonBool(true),
          }),
        },
      );

      expect(wire.body['reasoning'], <String, Object?>{
        'enabled': false,
        'exclude': true,
      });
    });

    test('Gemini generationConfig keeps maxOutputTokens', () async {
      final wire = _Wire.repeat(_geminiCandidate);
      final adapter = GeminiDVAIAdapter(
        apiKey: 'g',
        maxOutputTokens: 777,
        extraBody: const <String, DVJsonValue>{
          'generationConfig': DVJsonMap(<String, DVJsonValue>{
            'temperature': DVJsonNumber(0.3),
            'maxOutputTokens': DVJsonNumber(1),
          }),
        },
        send: wire.send,
      );

      await adapter.chat('hi');

      expect(wire.body['generationConfig'], <String, Object?>{
        'maxOutputTokens': 777,
        'temperature': 0.3,
      });
    });
  });

  group('OpenAI reasoning', () {
    test('off and effort map to reasoning_effort', () async {
      final wire = _Wire.repeat(_chatCompletion);
      final adapter = OpenAIDVAIAdapter(
        apiKey: 'k',
        reasoning: const DVAIReasoning.off(),
        send: wire.send,
      );

      await adapter.chat('a');
      await adapter.chat(
        'b',
        reasoning: const DVAIReasoning.effort(DVAIReasoningEffort.medium),
      );

      expect(wire.bodies[0]['reasoning_effort'], 'none');
      expect(wire.bodies[1]['reasoning_effort'], 'medium');
      expect(wire.bodies[0].containsKey('reasoning'), isFalse);
    });

    test('a token budget has no OpenAI field and is left out', () async {
      final wire = _Wire.repeat(_chatCompletion);
      final adapter = OpenAIDVAIAdapter(
        apiKey: 'k',
        reasoning: const DVAIReasoning.maxTokens(256),
        send: wire.send,
      );

      await adapter.chat('a');

      expect(wire.body.containsKey('reasoning_effort'), isFalse);
      expect(wire.body.containsKey('reasoning'), isFalse);
    });
  });

  group('Anthropic reasoning', () {
    test('off disables thinking', () async {
      final wire = _Wire.repeat(_anthropicMessage);
      final adapter = AnthropicDVAIAdapter(
        apiKey: 'k',
        reasoning: const DVAIReasoning.off(),
        send: wire.send,
      );

      await adapter.chat('a');

      expect(wire.body['thinking'], <String, Object?>{'type': 'disabled'});
    });

    test('effort goes to output_config beside the structured format',
        () async {
      final wire = _Wire.repeat(_anthropicMessage);
      final adapter = AnthropicDVAIAdapter(
        apiKey: 'k',
        reasoning: const DVAIReasoning.effort(DVAIReasoningEffort.low),
        send: wire.send,
      );

      await adapter.structuredOutput('a', _schema);

      final config = wire.body['output_config']! as Map<String, Object?>;
      expect(config['effort'], 'low');
      expect((config['format']! as Map<String, Object?>)['type'],
          'json_schema');
      expect(wire.body.containsKey('thinking'), isFalse);
    });

    test('maxTokens sets an extended-thinking budget', () async {
      final wire = _Wire.repeat(_anthropicMessage);
      final adapter = AnthropicDVAIAdapter(
        apiKey: 'k',
        reasoning: const DVAIReasoning.maxTokens(2048),
        send: wire.send,
      );

      await adapter.chat('a');

      expect(wire.body['thinking'], <String, Object?>{
        'type': 'enabled',
        'budget_tokens': 2048,
      });
    });
  });

  group('Gemini reasoning', () {
    test('off, effort and maxTokens map to thinkingConfig', () async {
      final wire = _Wire.repeat(_geminiCandidate);
      final adapter = GeminiDVAIAdapter(apiKey: 'g', send: wire.send);

      await adapter.chat('a', reasoning: const DVAIReasoning.off());
      await adapter.chat(
        'b',
        reasoning: const DVAIReasoning.effort(DVAIReasoningEffort.high),
      );
      await adapter.structuredOutput(
        'c',
        _schema,
        reasoning: const DVAIReasoning.maxTokens(1024),
      );

      Map<String, Object?> thinking(int index) =>
          (wire.bodies[index]['generationConfig']!
                  as Map<String, Object?>)['thinkingConfig']!
              as Map<String, Object?>;
      expect(thinking(0), <String, Object?>{'thinkingBudget': 0});
      expect(thinking(1), <String, Object?>{'thinkingLevel': 'HIGH'});
      expect(thinking(2), <String, Object?>{'thinkingBudget': 1024});
      expect(
        (wire.bodies[2]['generationConfig']!
            as Map<String, Object?>)['responseMimeType'],
        'application/json',
      );
    });
  });

  group('Ollama reasoning', () {
    test('off and effort map to think; a budget is left out', () async {
      final wire = _Wire.repeat(_ollamaMessage);
      final adapter = OllamaDVAIAdapter(send: wire.send);

      await adapter.chat('a', reasoning: const DVAIReasoning.off());
      await adapter.chat(
        'b',
        reasoning: const DVAIReasoning.effort(DVAIReasoningEffort.low),
      );
      await adapter.chat('c', reasoning: const DVAIReasoning.maxTokens(10));

      expect(wire.bodies[0]['think'], isFalse);
      expect(wire.bodies[1]['think'], 'low');
      expect(wire.bodies[2].containsKey('think'), isFalse);
    });
  });
}
