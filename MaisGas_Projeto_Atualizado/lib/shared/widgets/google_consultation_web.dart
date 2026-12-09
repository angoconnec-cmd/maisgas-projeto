import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

Future<bool> showGoogleConsultation(BuildContext context, Uri page) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (context) => Scaffold(
        appBar: AppBar(title: const Text('Consultar Google Maps')),
        body: SafeArea(
          top: false,
          child: HtmlElementView.fromTagName(
            tagName: 'iframe',
            onElementCreated: (element) {
              final frame = element as web.HTMLIFrameElement;
              frame.title = 'Consultar mapa de Moçâmedes';
              frame.referrerPolicy = 'no-referrer';
              frame.style
                ..width = '100%'
                ..height = '100%'
                ..border = '0';
              frame.src = page.toString();
            },
          ),
        ),
      ),
    ),
  );
  return true;
}
