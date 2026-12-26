import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/confirmar.dart';
import '../../core/erros.dart';
import '../../core/salvar.dart';
import '../../data/compra.dart';
import '../../data/familia.dart';
import '../../data/repositorio.dart';
import '../../state/store.dart';
import '../backup/backup_page.dart'
    show
        AbrirArquivo,
        CompartilharArquivo,
        abrirComSeletor,
        compartilharComSistema;

/// Instante (microssegundos) do último gasto já enviado ao celular central.
const chaveEnviadoAte = 'familia_enviado_ate';

/// Família com celular central: os outros celulares enviam os gastos novos;
/// o central recebe e junta sem duplicar.
class FamiliaPage extends StatefulWidget {
  final AbrirArquivo abrirArquivo;
  final CompartilharArquivo compartilhar;
  const FamiliaPage(
      {this.abrirArquivo = abrirComSeletor,
      this.compartilhar = compartilharComSistema,
      super.key});

  @override
  State<FamiliaPage> createState() => _FamiliaPageState();
}

class _FamiliaPageState extends State<FamiliaPage> {
  int? _enviadoAte; // null: lendo

  @override
  void initState() {
    super.initState();
    () async {
      var v = 0;
      try {
        v = (await SharedPreferences.getInstance()).getInt(chaveEnviadoAte) ??
            0;
      } on Exception {
        // sem preferência: tudo conta como novo (o central não duplica)
      }
      if (mounted) setState(() => _enviadoAte = v);
    }();
  }

  Future<void> _enviar(List<Compra> cs) async {
    final store = context.read<Store>();
    final nome =
        'mesquevem-gastos-${DateTime.now().toIso8601String().substring(0, 10)}.json';
    if (!await avisandoFalha(context,
        () => widget.compartilhar(nome, pacoteDe(cs, store.gastadores)),
        falha: 'Não foi possível enviar')) {
      return;
    }
    if (!mounted) return;
    // o compartilhamento não diz se a mensagem saiu: pergunta antes de marcar
    if (!await confirmar(
        context,
        'Conseguiu enviar o arquivo para o celular central?\n\n'
        'Se não, toque em "Ainda não": os gastos continuam como novos.',
        acao: 'Sim, marcar ${cs.length} como enviados',
        cancelar: 'Ainda não')) {
      return;
    }
    // ponytail: limita a agora; um id com relógio adiantado não esconde os
    // gastos lançados depois (ele vai de novo, e o central não duplica)
    final agora = DateTime.now().microsecondsSinceEpoch;
    final maior = cs.map(instanteDe).reduce((a, b) => a > b ? a : b);
    final ate = maior > agora ? agora : maior;
    try {
      await (await SharedPreferences.getInstance())
          .setInt(chaveEnviadoAte, ate);
    } on Exception {
      // não marcou: no próximo envio vão de novo, e o central não duplica
    }
    if (mounted) setState(() => _enviadoAte = ate);
  }

  Future<void> _receber() async {
    final store = context.read<Store>();
    final msg = ScaffoldMessenger.of(context);
    Dados? pacote;
    final aberto = await avisandoFalha(context, () async {
      try {
        final texto = await widget.abrirArquivo();
        if (texto != null) pacote = lerPacote(texto);
      } on DadosDeVersaoMaisNova {
        throw const ErroDoApp('o arquivo é de uma versão mais nova do app; '
            'atualize o app para recebê-lo');
      } on FormatException catch (e) {
        throw ErroDoApp('arquivo inválido (${e.message})');
      }
    }, falha: 'Não foi possível receber, nada foi alterado');
    final p = pacote;
    if (!aberto || p == null || !mounted) return;
    final previa = store.previaPacote(p);
    if (previa.novos == 0) {
      msg.showSnackBar(const SnackBar(
          content: Text('Nada novo: esses gastos já estavam aqui')));
      return;
    }
    if (!await confirmar(
        context,
        'Juntar ${previa.novos} gastos novos'
        '${previa.repetidos > 0 ? ' (${previa.repetidos} já estavam aqui)' : ''}?'
        '${previa.gastadoresNovos.isEmpty ? '' : '\n\nGastadores novos: '
            '${previa.gastadoresNovos.join(', ')}.'}',
        acao: 'Juntar')) {
      return;
    }
    if (!mounted) return;
    ResultadoPacote? r;
    if (await avisandoFalha(
        context, () async => r = await store.receberPacote(p),
        falha: 'Não foi possível receber, nada foi alterado')) {
      msg.showSnackBar(SnackBar(content: Text('${r!.novos} gastos recebidos')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final ate = _enviadoAte;
    final pendentes = ate == null
        ? const <Compra>[]
        : [
            for (final c in store.compras)
              if (instanteDe(c) > ate) c
          ];
    final pequeno = Theme.of(context).textTheme.bodySmall;
    return Scaffold(
      appBar: AppBar(title: const Text('Família')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Escolham um celular central, o de quem cuida das contas. '
            'Os outros enviam para ele os gastos novos, e lá fica tudo junto: '
            'previsão, teto e insights da família inteira.'),
        const SizedBox(height: 8),
        Text(
            '• Gastos recorrentes, só no central (senão aparecem duas vezes).\n'
            '• Editar ou apagar depois de enviar não chega ao central: '
            'corrija lá.\n'
            '• Sem nuvem: o arquivo vai por WhatsApp, e-mail ou o que você '
            'escolher.\n'
            '• O arquivo não é criptografado: leva os gastos e o nome e '
            'aniversário de quem gastou. Mande só para a família e apague a '
            'conversa depois, se quiser.',
            style: pequeno),
        const SizedBox(height: 24),
        Text('Neste celular não é o central?',
            style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        FilledButton.icon(
          icon: const Icon(Icons.send),
          label: Text(ate == null
              ? 'Enviar meus gastos novos'
              : pendentes.isEmpty
                  ? 'Nada novo para enviar'
                  : 'Enviar meus gastos novos (${pendentes.length})'),
          onPressed: pendentes.isEmpty ? null : () => _enviar(pendentes),
        ),
        const SizedBox(height: 24),
        Text('Este é o celular central?',
            style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.call_received),
          label: const Text('Receber gastos de outro celular'),
          onPressed: _receber,
        ),
      ]),
    );
  }
}
