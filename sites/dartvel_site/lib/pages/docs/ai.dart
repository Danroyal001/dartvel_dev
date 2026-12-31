import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel AI: chat, structured output, embeddings and tools',
  description: 'Call Anthropic, OpenAI, Gemini, OpenRouter or a local Ollama '
      'model through one API, and turn any backend function into a '
      'tool a model can call.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsAiPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docsai,
      lead: <String>[
        'Call Anthropic, OpenAI, Gemini, OpenRouter or a local Ollama model '
            'through one API, DV.AI.',
        'Turn a backend function into a tool a model can call, with the JSON '
            'Schema written for you.',
      ],
      sections: <DocsSection>[
        DocsSection(
          id: 'configure',
          title: 'Pick a provider',
          children: <Widget>[
            DocsCode('ai-configure'),
            DocsTable(columns: <String>[
              'Adapter',
              'Calls',
            ], rows: <List<String>>[
              <String>['AnthropicDVAIAdapter', 'Anthropic. No embeddings or '
                  'transcription'],
              <String>['OpenAIDVAIAdapter', 'OpenAI, including Whisper for '
                  'transcription'],
              <String>['OpenRouterDVAIAdapter', 'OpenRouter, with the OpenAI '
                  'request shape'],
              <String>['GeminiDVAIAdapter', 'Google Gemini, with embeddings and transcription'],
              <String>['OllamaDVAIAdapter', 'A local Ollama server, '
                  'localhost:11434 by default'],
              <String>['LocalDVAIAdapter', 'Nothing. A predictable answer for tests '
                  'and offline work'],
            ]),
            DocsText('Nothing picks a provider for you. Call configure once at '
                'start-up, or every call throws.'),
          ],
        ),
        DocsSection(
          id: 'call',
          title: 'Chat, extract and embed',
          children: <Widget>[
            DocsCode('ai-chat'),
            Bullets(<String>[
              'structuredOutput takes a JSON Schema and returns a map in that '
                  'shape.',
              'embed returns a vector you can store and search.',
              'transcribe and runAgent are there too. A provider that cannot do '
                  'one throws UnsupportedError.',
            ]),
          ],
        ),
        DocsSection(
          id: 'reasoning',
          title: 'Pay only for the thinking you need',
          children: <Widget>[
            DocsText('Many models think before they answer, and every thinking '
                'token is billed. For translation and other plain text work '
                'that can be most of the cost. On deepseek-v4.1-flash through '
                'OpenRouter, thinking took 2,537 of 2,765 output tokens for one '
                'translation. With it off, the same call cost 6 to 10 times '
                'less, with the same quality.'),
            DocsCode('ai-reasoning'),
            DocsTable(columns: <String>[
              'Adapter',
              'off()',
              'effort(level)',
              'maxTokens(n)',
            ], rows: <List<String>>[
              <String>['OpenRouter', 'reasoning.enabled false',
                  'reasoning.effort', 'reasoning.max_tokens'],
              <String>['OpenAI', 'reasoning_effort none', 'reasoning_effort',
                  'Not sent. OpenAI has no budget field'],
              <String>['Anthropic', 'thinking disabled', 'output_config.effort',
                  'thinking budget_tokens'],
              <String>['Gemini', 'thinkingBudget 0', 'thinkingLevel',
                  'thinkingBudget'],
              <String>['Ollama', 'think false', 'think level',
                  'Not sent. Ollama has no budget field'],
            ]),
            Bullets(<String>[
              'Set reasoning on the adapter. A call\'s own reasoning wins for '
                  'that call. DVAIAgentRequest takes one too.',
              'With no setting, nothing is sent and the model\'s default '
                  'applies, as before.',
              'A model that refuses a value answers with an error. You get '
                  'DVAIProviderException, never a quiet fallback. Newer Claude '
                  'models always think, so use effort low there instead of off.',
            ]),
            DocsNote('Fields Dartvel does not cover yet',
                'Pass extraBody, a DVJsonObject, on the adapter or on one call. '
                'It only adds fields. It never replaces the model, the '
                'messages, the token limit, the tools or the reasoning field '
                'the adapter writes, and a call\'s extraBody wins over the '
                'adapter\'s.'),
          ],
        ),
        DocsSection(
          id: 'tools',
          title: 'Let a model call your code',
          children: <Widget>[
            DocsCode('ai-tool'),
            Bullets(<String>[
              '`dartvel routes` writes a JSON Schema and a handler for each public '
                  '@DVAITool function under lib/backend.',
              'The generated backend registers every tool before it serves.',
              'An argument of the wrong type is refused by name, so a tool '
                  'never runs on a guessed value.',
            ]),
            DocsNote('Serve your tools over MCP',
                'DVMcpServer answers tools/list and tools/call for the '
                'registered tools, and DVMcpClient adopts the tools of another '
                'MCP server. `dartvel mcp` is a different server: it lets a '
                'coding agent read your project\'s routes, models and jobs.'),
            DocsNote('Offer your tools to the browser\'s agent',
                'In a browser with WebMCP, a draft standard, a Dartvel web app '
                'offers each backend function marked as an AI tool to the '
                'agent the person uses. The agent calls the same function the '
                'app calls, so the function\'s policy decides, as it does for a '
                'button. Browsers without WebMCP are not affected.'),
          ],
        ),
        DocsSection(
          id: 'operations',
          title: 'Run a prompt with a budget and a fallback',
          children: <Widget>[
            DocsCode('ai-feature'),
            Bullets(<String>[
              'Prompts are versioned. A stored override can be rolled back, and '
                  'every change is kept in an audit list.',
              'A budget is a usage meter checked before the call. A budgeted '
                  'run needs an idempotency key, so a retry is counted once.',
              'The result says what happened: answered, degraded, refused by the '
                  'budget, or unavailable.',
            ]),
            DocsText('DVAIEval replays golden transcripts against a feature and '
                'fails when too few match.'),
            DocsStatus('AI Operations', missing: <String>[
              'Prompts and features are registered in code. No generator reads '
                  '@DVPrompt or @DVAIFeature, and nothing is wired into DV.AI.',
              'The prompt store is in memory, and there is no `dartvel ai eval` '
                  'command.',
              'Tokens are estimated at 4 characters each, since adapters report '
                  'no usage.',
            ]),
          ],
        ),
        DocsSection(
          id: 'status',
          title: 'Status',
          children: <Widget>[
            DocsStatus('AI', missing: <String>[
              'A tool\'s schema has a type per parameter and no descriptions or '
                  'enums.',
              'A tool that returns a type DVJsonCodec cannot encode throws when '
                  'the result is sent.',
            ]),
          ],
        ),
      ],
    );
