// Árbol navideño — app de control por Bluetooth.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ble.dart';
import 'pantallas.dart';
import 'widgets.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // El fondo se dibuja también detrás de la barra de estado y la de navegación.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  runApp(const AppArbol());
}

class AppArbol extends StatelessWidget {
  const AppArbol({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Árbol navideño',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: cRojo),
        fontFamily: 'VT323',
        scaffoldBackgroundColor: cMarino,
      ),
      home: const Inicio(),
    );
  }
}

class Inicio extends StatefulWidget {
  const Inicio({super.key});
  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> {
  int _pestana = 0; // 0 Control, 1 Ajustes, 2 Cuidados

  @override
  void initState() {
    super.initState();
    Arbol.i.addListener(_refrescar);
    Arbol.i.iniciar();
  }

  @override
  void dispose() {
    Arbol.i.removeListener(_refrescar);
    super.dispose();
  }

  void _refrescar() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // Sin 'const' para que se redibujen cuando cambia el estado del árbol.
    final pantallas = <Widget>[PantallaControl(), PantallaAjustes(), PantallaCuidados()];
    const fondos = ['fondo_control.jpg', 'fondo.jpg', 'fondo.jpg'];
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Lienzo(
        fondo: fondos[_pestana],
        child: IndexedStack(index: _pestana, children: pantallas),
        menu: Menu(actual: _pestana, ir: (k) => setState(() => _pestana = k)),
      ),
    );
  }
}
