import 'package:flutter/material.dart';
import 'dartvel_client/dartvel_client.dart';

void main(List<String> args) => DV.run(args);

@DVAppRoot()
Widget _appRoot(BuildContext context, DVAppParts parts) => MaterialApp.router(
      title: 'Dartvel App',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      routerConfig: parts.router,
    );
