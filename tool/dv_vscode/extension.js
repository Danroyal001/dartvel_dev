// Starts the Dartvel .dv language server (`dartvel dv lsp`) for .dv files.
'use strict';

const vscode = require('vscode');
const { LanguageClient } = require('vscode-languageclient/node');

const installHelp = 'Install the Dartvel CLI: https://dartvel.dev/docs/cli';
let client;

async function activate(context) {
  const settings = vscode.workspace.getConfiguration('dartvel.dv');
  const command = settings.get('command', 'dartvel');
  const args = settings.get('args', ['dv', 'lsp']);

  const serverOptions = { command, args };
  const clientOptions = {
    documentSelector: [{ scheme: 'file', language: 'dv' }],
    synchronize: {
      fileEvents: vscode.workspace.createFileSystemWatcher('**/*.dv'),
    },
  };

  client = new LanguageClient('dartvel-dv', 'Dartvel .dv', serverOptions, clientOptions);
  try {
    await client.start();
  } catch (error) {
    client = undefined;
    const reason = error && error.message ? error.message : String(error);
    vscode.window.showErrorMessage(
      `Could not start the .dv language server with "${command} ${args.join(' ')}" (${reason}). ` +
        `${installHelp}, or set "dartvel.dv.command" to its full path.`
    );
  }
  context.subscriptions.push({ dispose: () => deactivate() });
}

function deactivate() {
  if (!client) return undefined;
  const running = client;
  client = undefined;
  return running.stop();
}

module.exports = { activate, deactivate };
