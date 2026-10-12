import 'dart:async';

import 'package:dartvel_example/dartvel_client/dartvel_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'shop/account.dart';
import 'shop/appearance.dart';
import 'shop/cart.dart';
import 'shop/catalog.dart';
import 'shop/saved.dart';
import 'theme/palette.dart';

void main(List<String> args) => DV.run(args);

@DVAppRoot()
Widget _appRoot(BuildContext context, DVAppParts parts) {
  configureDartvelExample();
  return ProviderScope(
    child: Builder(
      builder: (BuildContext context) => MaterialApp.router(
        title: 'Oakline Coffee',
        debugShowCheckedModeBanner: false,
        routerConfig: parts.router,
        theme: shopTheme(Palette.light),
        darkTheme: shopTheme(Palette.dark),
        themeMode: context.global<Appearance>().mode,
      ),
    ),
  );
}

void configureDartvelExample() {
  final DVLocalAuthProvider auth = DVLocalAuthProvider();
  DV.Auth.configure(auth);
  DV.AI.configure(const LocalDVAIAdapter());
  DV.Database.configure(MemoryDVDatabaseAdapter());
  resetShopStore();
  DV.Notifications.register(DVMemoryNotificationProvider());
  DV.Notifications.mail.useProvider(DVMemoryMailProvider());
  Analytics.register(LocalAnalyticsProvider());

  DV.global<Cart>(const Cart());
  DV.global<SavedCoffees>(const SavedCoffees(<String>{'yirgacheffe'}));
  DV.global<Account>(const Account());
  DV.global<Appearance>(Appearance(DV.Theme.mode));

  unawaited(openShopStore().then((_) => registerDemoAccount(auth)));
}
