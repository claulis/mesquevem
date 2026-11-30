import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Guardado no aparelho quando a pessoa toca em "Entendi" no primeiro uso.
const chaveAvisoPrivacidade = 'aviso_privacidade_visto';

const textosAvisoPrivacidade = [
  'Sem cadastro, sem senha, sem nuvem, sem saber quem você é e como gasta '
      'seu dinheiro. Você é dono dos seus dados.',
  'Se perder o celular, os dados vão junto. Faça backup.',
  'O app só usa a internet para atualizar a versão.',
];
const botaoAvisoPrivacidade =
    'Entendi, eu sou responsável pelas minhas informações.';

/// true se o aviso ainda não foi aceito neste aparelho. Sem como ler a
/// preferência, não mostra (o aviso não pode travar o app).
Future<bool> avisoPendente() async {
  try {
    return !((await SharedPreferences.getInstance())
            .getBool(chaveAvisoPrivacidade) ??
        false);
  } on Exception {
    return false;
  }
}

/// Aviso de privacidade: na primeira abertura (com [aoEntender]) e, depois,
/// por Config → Sobre a privacidade (o botão só volta).
class AvisoPrivacidadePage extends StatelessWidget {
  final Future<void> Function()? aoEntender;
  const AvisoPrivacidadePage({this.aoEntender, super.key});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      appBar: aoEntender == null ? AppBar() : null,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: Column(children: [
                    Icon(Icons.lock_outline,
                        size: 64, color: tema.colorScheme.primary),
                    for (final t in textosAvisoPrivacidade) ...[
                      const SizedBox(height: 24),
                      Text(t,
                          textAlign: TextAlign.center,
                          style: tema.textTheme.titleMedium),
                    ],
                  ]),
                ),
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                    padding: const EdgeInsets.all(16)),
                onPressed: () async {
                  final f = aoEntender;
                  if (f != null) return f();
                  Navigator.pop(context);
                },
                child: const Text(botaoAvisoPrivacidade,
                    textAlign: TextAlign.center),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
