import 'package:flutter/material.dart';

/// Acceso público de solo lectura que ya usaba la aplicación (respaldo, RNF-02).
const String kSupabaseUrl = 'https://vzmnlkqdwuaiauznlijz.supabase.co';
const String kSupabaseKey = 'sb_publishable_JrzuRZu5E5J7aopUX8_5ow_lupeOMX9';

/// API en producción. En localhost y en el servidor propio se usa `/api` del mismo sitio.
/// Se puede cambiar al compilar: `--dart-define=API_URL=https://...`
const String kApiUrl = String.fromEnvironment('API_URL');
const String kApiSupabase = '$kSupabaseUrl/functions/v1/api';

/// Paleta corporativa. No agregar otros colores a la interfaz (constitución, punto 7).
abstract final class Paleta {
  static const azul = Color(0xFF003DA5);
  static const rojo = Color(0xFFC8102E);
  static const gris = Color(0xFF666666);
  static const claro = Color(0xFFEDEDED);
  static const blanco = Color(0xFFFFFFFF);
}

/// Colores según el tema elegido. El oscuro usa los fondos de la aplicación original.
abstract final class Tono {
  static bool oscuro = false;
  static Color get fondo => oscuro ? const Color(0xFF121212) : Paleta.claro;
  static Color get tarjeta => oscuro ? const Color(0xFF1E1E1E) : Paleta.blanco;
  static Color get texto => oscuro ? Paleta.claro : Paleta.gris;
  static Color get marca => oscuro ? Paleta.blanco : Paleta.azul;
  static Color get linea => oscuro ? Paleta.gris : Paleta.claro;

  /// El rojo corporativo no se lee sobre fondo oscuro: allí el texto va blanco sobre rojo.
  static TextStyle get alerta => TextStyle(
        color: oscuro ? Paleta.blanco : Paleta.rojo, backgroundColor: oscuro ? Paleta.rojo : null, fontWeight: FontWeight.w700);
}

ThemeData temaLeti() {
  final esquema = ColorScheme(
    brightness: Tono.oscuro ? Brightness.dark : Brightness.light,
    primary: Tono.marca,
    onPrimary: Tono.oscuro ? Paleta.azul : Paleta.blanco,
    primaryContainer: Tono.oscuro ? Paleta.azul : Paleta.claro,
    onPrimaryContainer: Tono.marca,
    secondary: Paleta.gris,
    onSecondary: Paleta.blanco,
    secondaryContainer: Tono.oscuro ? Paleta.azul : Paleta.claro,
    onSecondaryContainer: Tono.marca,
    error: Paleta.rojo,
    onError: Paleta.blanco,
    surface: Tono.tarjeta,
    onSurface: Tono.texto,
    onSurfaceVariant: Tono.texto,
    outline: Paleta.gris,
    outlineVariant: Tono.linea,
    surfaceTint: Tono.tarjeta,
    surfaceContainerLowest: Tono.tarjeta,
    surfaceContainerLow: Tono.tarjeta,
    surfaceContainer: Tono.tarjeta,
    surfaceContainerHigh: Tono.tarjeta,
    surfaceContainerHighest: Tono.oscuro ? Tono.fondo : Paleta.claro,
    inverseSurface: Paleta.azul,
    onInverseSurface: Paleta.blanco,
  );
  final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(6));
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Roboto',
    colorScheme: esquema,
    scaffoldBackgroundColor: Tono.fondo,
    cardTheme: CardThemeData(
      color: Tono.tarjeta,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: forma, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        backgroundColor: Paleta.azul, foregroundColor: Paleta.blanco,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: forma,
        side: BorderSide(color: Tono.marca),
        foregroundColor: Tono.marca,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder(), isDense: true),
    dividerTheme: DividerThemeData(color: Tono.linea, space: 1),
  );
}
