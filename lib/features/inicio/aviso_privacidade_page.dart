import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Guardado no aparelho quando a pessoa toca em "Entendi" no primeiro uso.
const chaveAvisoPrivacidade = 'aviso_privacidade_visto';

/// Aparecem uma a uma e são riscadas (modelo "Riscados").
const palavrasRiscadas = [
  ('📋', 'cadastro'),
  ('🔑', 'senha'),
  ('☁️', 'nuvem'),
  ('🕵️', 'espião'),
];
const textosAvisoPrivacidade = [
  'Ninguém sabe quem você é nem como gasta seu dinheiro.',
  'Você é dono dos seus dados.',
  '📱 Perdeu o celular? Os dados vão junto. Faça backup.',
  '🌐 Internet? Só para atualizar a versão.',
];
const botaoAvisoPrivacidade =
    'Entendi, eu sou responsável pelas minhas informações.';

/// Só em Config → Sobre a privacidade. Cita os artigos sem transcrever a lei
/// (a Lei 15.352/2026 mudou a redação de alguns incisos).
const tituloLgpd = 'Você e a LGPD (Lei 13.709/2018)';
const textosLgpd = [
  (
    '',
    'Quem cuida dos seus dados é você. O app não coleta, não envia e não '
        'vende nada. Como você o usa para organizar a própria vida, sem fim '
        'comercial, a lei nem se aplica a esse uso (art. 4º, I). Mesmo assim, o '
        'app segue os princípios dela (art. 6º):'
  ),
  (
    'Só o necessário',
    'gasto, valor, data, categoria e quem gastou. Nada de '
        'CPF, e-mail, telefone ou localização.'
  ),
  (
    'Só para você',
    'os dados servem para mostrar seus gastos e a previsão. '
        'Sem anúncio, sem perfil, sem rastreio.'
  ),
  (
    'Guardado com cuidado',
    'os dados ficam na área privada do app, que outros '
        'apps não leem, e nem o backup automático do Android leva para a nuvem. '
        'A atualização só baixa por https e confere a assinatura do arquivo.'
  ),
  ('Às claras', 'este texto existe, e o código do app é aberto no GitHub.'),
  (
    'Seus direitos (art. 18)',
    'ver tudo nas telas (acesso), editar qualquer '
        'item (correção), exportar em Config → Backup (portabilidade) e excluir '
        'itens ou desinstalar o app (eliminação).'
  ),
  (
    'Dados da família',
    'gastador pode ter aniversário e sexo. São dados de '
        'outra pessoa, então combine com ela antes de cadastrar.'
  ),
  (
    'Internet',
    'só para perguntar ao GitHub se há versão nova. Ele vê o '
        'endereço do celular, como qualquer site vê, mas nenhum dado seu vai '
        'junto.'
  ),
];

const _risco = Color(0xFFFFCF5C);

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
/// por Config → Sobre a privacidade (o botão só volta, e aparece a LGPD).
class AvisoPrivacidadePage extends StatefulWidget {
  final Future<void> Function()? aoEntender;
  const AvisoPrivacidadePage({this.aoEntender, super.key});

  @override
  State<AvisoPrivacidadePage> createState() => _AvisoPrivacidadePageState();
}

class _AvisoPrivacidadePageState extends State<AvisoPrivacidadePage>
    with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 3000));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_anim.isAnimating || _anim.isCompleted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _anim.value = 1;
    } else {
      _anim.forward();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  /// Progresso (0–1) do trecho [ini]–[fim], em ms, da animação de 3 s.
  double _v(int ini, int fim) =>
      Interval(ini / 3000, (fim > 3000 ? 3000 : fim) / 3000,
              curve: Curves.easeOut)
          .transform(_anim.value);

  Widget _entra(int ms, Widget filho) => AnimatedBuilder(
        animation: _anim,
        child: filho,
        builder: (_, f) {
          final v = _v(ms, ms + 450);
          return Opacity(
              opacity: v,
              child: Transform.translate(
                  offset: Offset(0, 12 * (1 - v)), child: f));
        },
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final cor = cs.onPrimary;
    final config = widget.aoEntender == null;
    final corpo = tt.bodyLarge?.copyWith(color: cor, height: 1.4);

    final conteudo = <Widget>[
      for (final (i, (emoji, palavra)) in palavrasRiscadas.indexed)
        _entra(
          150 + i * 120,
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Text(emoji, style: const TextStyle(fontSize: 28)),
              const SizedBox(width: 14),
              Stack(alignment: Alignment.centerLeft, children: [
                Text(palavra,
                    style: tt.headlineMedium
                        ?.copyWith(color: cor, fontWeight: FontWeight.w900)),
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _anim,
                    builder: (_, __) => FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: _v(800 + i * 350, 1150 + i * 350),
                      child: Center(child: Container(height: 4, color: _risco)),
                    ),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      const SizedBox(height: 20),
      _entra(
          2300,
          Text.rich(TextSpan(style: corpo, children: [
            TextSpan(text: '${textosAvisoPrivacidade[0]} '),
            TextSpan(
                text: textosAvisoPrivacidade[1],
                style: const TextStyle(
                    color: _risco, fontWeight: FontWeight.bold)),
          ]))),
      const SizedBox(height: 14),
      _entra(2600, Text(textosAvisoPrivacidade[2], style: corpo)),
      const SizedBox(height: 6),
      _entra(2600, Text(textosAvisoPrivacidade[3], style: corpo)),
      const SizedBox(height: 28),
      _entra(
        2800,
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: cor,
                foregroundColor: cs.primary,
                padding: const EdgeInsets.all(16)),
            onPressed: () async {
              final f = widget.aoEntender;
              if (f != null) return f();
              Navigator.pop(context);
            },
            child:
                const Text(botaoAvisoPrivacidade, textAlign: TextAlign.center),
          ),
        ),
      ),
      if (config) ...[
        const SizedBox(height: 36),
        Text(tituloLgpd,
            style: tt.titleLarge
                ?.copyWith(color: cor, fontWeight: FontWeight.bold)),
        for (final (titulo, texto) in textosLgpd) ...[
          const SizedBox(height: 12),
          Text.rich(TextSpan(style: corpo, children: [
            if (titulo.isNotEmpty)
              TextSpan(
                  text: '$titulo: ',
                  style: const TextStyle(
                      color: _risco, fontWeight: FontWeight.bold)),
            TextSpan(text: texto),
          ])),
        ],
      ],
    ];

    return Scaffold(
      backgroundColor: cs.primary,
      appBar: config
          ? AppBar(
              backgroundColor: Colors.transparent,
              foregroundColor: cor,
              elevation: 0)
          : null,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (_, c) => SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight - 48),
              child: Column(
                  mainAxisAlignment: config
                      ? MainAxisAlignment.start
                      : MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: conteudo),
            ),
          ),
        ),
      ),
    );
  }
}
