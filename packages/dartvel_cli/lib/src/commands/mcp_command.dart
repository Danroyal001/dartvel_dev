import 'dart:io';

import 'package:dartvel_core/dartvel.dart' show DVCommand;

import '../mcp/framework_mcp_server.dart';
import 'dv_command_adapter.dart';

/// `dartvel mcp` — serves Dartvel's own tools to a coding agent over MCP.
///
/// The transport is stdio, so the process speaks newline-delimited JSON-RPC on
/// stdin and stdout and must print nothing else to stdout: a stray log line is
/// a parse error to the client.
@DVCommand(
  description: "Serve Dartvel's project-graph inspectors to a coding agent over MCP.",
  invocation: 'dartvel mcp',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _mcp() async {
  // Diagnostics go to stderr. stdout belongs to the protocol.
  stderr.writeln('dartvel mcp: serving the project graph for ${Directory.current.path}');
  await DartvelFrameworkMcpServer(root: Directory.current.path).serve();
}

/// `dartvel mcp`, registered from the generated table.
class McpCommand extends DVCommandAdapter {
  McpCommand() : super(dvGeneratedCommand('mcp'));
}
