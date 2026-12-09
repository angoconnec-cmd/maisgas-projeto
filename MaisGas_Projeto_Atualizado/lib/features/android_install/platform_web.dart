import 'dart:ui_web' as ui_web;

bool get isAndroidWebInstaller =>
    ui_web.browser.operatingSystem == ui_web.OperatingSystem.android;
