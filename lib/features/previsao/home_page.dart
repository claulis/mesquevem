import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../data/divisao.dart';
import '../../state/fundo.dart';
import '../../state/privacidade.dart';
import '../../state/store.dart';
import '../compras/compras_page.dart';
import '../compras/gastos_da_categoria_page.dart';
import '../config/config_page.dart';
import '../graficos/graficos.dart';
import '../graficos/graficos_page.dart';
import 'insights.dart';
import 'insights_page.dart';
import 'previsao.dart';
import 'resumo.dart';

/// Cores pedidas para o limite (azul claro) e o teto (azul); acima do limite,
/// vermelho.
// azul claro mais escuro que Colors.lightBlue: contraste legível no branco
const corLimite = Color(0xFF0277BD),
    corTeto = Colors.blue,
    corAcima = Colors.red;

/// No tema escuro o azul do limite precisa ser mais claro para ser legível.
const corLimiteEscuro = Color(0xFF4FC3F7);
Color corDoLimite(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? corLimiteEscuro
        : corLimite;

const textoBoasVindas = 'Bem-vindo ao Mês que Vem!';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();

  /// Linha de uma categoria: nome e gasto do mês; embaixo, o limite (se
  /// houver) em azul claro, ou vermelho se o gasto passou dele, com uma barra
  /// de gasto ÷ limite.
  static Widget _categoria(BuildContext context, TipoCategoria tipo,
      String nome, double gasto, double? limite, DateTime mes) {
    final acima = limite != null && gasto > limite;
    final cor = acima ? corAcima : corDoLimite(context);
    return ListTile(
      dense: true,
      title: Text(nome),
      // toque: os gastos que formam o valor
      onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => GastosDaCategoriaPage(tipo, nome, mes))),
      subtitle: limite == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  Text('Limite: ${fmtValor(limite)}',
                      style: TextStyle(color: cor)),
                  // não só a cor: quem não distingue vermelho também vê
                  if (acima) ...[
                    const SizedBox(width: 6),
                    const Icon(Icons.warning_amber, size: 14, color: corAcima),
                    const Text(' acima do limite',
                        style: TextStyle(color: corAcima)),
                  ],
                ]),
                const SizedBox(height: 4),
                LinearProgressIndicator(
                  value: (gasto / limite).clamp(0.0, 1.0),
                  color: cor,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                ),
              ],
            ),
      trailing: Text(fmtValor(gasto),
          style: acima ? const TextStyle(color: corAcima) : null),
    );
  }

  /// Painel sanfona com o total do mês à direita; vazio, "Nenhum gasto no
  /// mês". Começa fechado: a tela abre enxuta e o toque mostra os itens.
  static Widget _painel(BuildContext context, String titulo, double total,
          List<Widget> itens) =>
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text(titulo, style: Theme.of(context).textTheme.titleSmall),
        subtitle: Text(fmtValor(total)),
        children: itens.isEmpty
            ? const [ListTile(dense: true, title: Text('Nenhum gasto no mês'))]
            : itens,
      );

  /// Painel "Por categoria"/"Por evento": as com gasto no mês, da maior para
  /// a menor. As sem gasto ficam recolhidas (categorias) ou somem (eventos,
  /// que só fazem sentido no mês em que acontecem).
  static Widget _secao(BuildContext context, Store store, String titulo,
      TipoCategoria tipo, Map<String, double> gastos, DateTime mes) {
    double g(String n) => gastos[n] ?? 0;
    final nomes = [...store.categorias(tipo)]
      ..sort((a, b) => g(b).compareTo(g(a)));
    final com = nomes.where((n) => g(n) > 0).toList();
    final sem = nomes.where((n) => g(n) <= 0).toList();
    return _painel(context, titulo, com.fold(0.0, (s, n) => s + g(n)), [
      for (final n in com)
        _categoria(context, tipo, n, g(n), store.limite(tipo, n), mes),
      if (tipo == TipoCategoria.compra && sem.isNotEmpty)
        ExpansionTile(
          dense: true,
          title: Text('Sem gasto no mês (${sem.length})'),
          children: [
            for (final n in sem)
              _categoria(context, tipo, n, 0, store.limite(tipo, n), mes),
          ],
        ),
    ]);
  }

  /// Painel "Por gastador": o lançado para cada um no mês, do maior para o
  /// menor; os sem gastador numa linha "Todos" (sem rateio, para bater com a
  /// lista aberta no toque).
  static Widget _secaoGastador(
      BuildContext context, Store store, DateTime mes) {
    final gastos = porGastador(store.compras, mes, (id) => id)
        .entries
        .where((e) => e.value > 0)
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return _painel(
        context, 'Por gastador', gastos.fold(0.0, (s, e) => s + e.value), [
      for (final MapEntry(key: id, value: v) in gastos)
        ListTile(
          dense: true,
          title: Text(store.nomeGastador(id)),
          trailing: Text(fmtValor(v)),
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => GastosDaCategoriaPage.doGastador(
                      id, store.nomeGastador(id), mes))),
        ),
    ]);
  }

  /// Gasto do mês sobre o teto, com uma marca no ritmo ideal para hoje
  /// (dia de hoje / dias do mês). Azul; vermelha se passou do teto. Mês já
  /// fechado ([hoje] null) não tem ritmo ideal.
  static Widget _barraTeto(
      BuildContext context, double gasto, double teto, DateTime? hoje) {
    final ideal =
        hoje == null ? null : hoje.day / diasNoMes(hoje.year, hoje.month);
    final trilho = Theme.of(context).colorScheme.surfaceContainerHighest;
    return Column(children: [
      const SizedBox(height: 8),
      SizedBox(
        key: const Key('barraTeto'),
        height: 14,
        child: LayoutBuilder(
          builder: (context, c) => Stack(children: [
            Container(
                decoration: BoxDecoration(
                    color: trilho, borderRadius: BorderRadius.circular(7))),
            FractionallySizedBox(
              widthFactor: (gasto / teto).clamp(0.0, 1.0),
              child: Container(
                  decoration: BoxDecoration(
                      color: gasto > teto ? corAcima : corTeto,
                      borderRadius: BorderRadius.circular(7))),
            ),
            // largura < 2: o clamp abaixo teria limite superior menor que o inferior
            if (ideal != null && c.maxWidth >= 2)
              Positioned(
                left: (c.maxWidth * ideal - 1).clamp(0.0, c.maxWidth - 2),
                top: 0,
                bottom: 0,
                // cor do texto do tema: aparece no claro e no escuro
                child: Container(
                    width: 2,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6)),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 4),
      Text(
          '${fmtValor(gasto)} de ${fmtValor(teto)}'
          '${ideal == null ? '' : ' · ideal até hoje: ${fmtValor(teto * ideal)}'}',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall),
    ]);
  }
}

class _HomePageState extends State<HomePage> {
  /// Primeiro uso (nenhuma compra): em vez de vários R$ 0,00, os dois
  /// passos para o app começar a funcionar.
  Widget _boasVindas(BuildContext context, double? teto) {
    final tema = Theme.of(context).textTheme;
    return Card(
      key: const Key('boasVindas'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(textoBoasVindas, style: tema.titleLarge),
          const SizedBox(height: 8),
          const Text('Em dois passos o app começa a acompanhar e a prever '
              'os gastos da família.'),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.add_shopping_cart),
            title: const Text('1. Cadastre o primeiro gasto'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => ComprasPage.formulario(context),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(teto == null ? Icons.savings : Icons.check_circle),
            title: Text(teto == null
                ? '2. Defina um teto de gastos (opcional)'
                : '2. Teto definido: ${fmtValor(teto)}'),
            subtitle: const Text('Quanto a família pode gastar por mês'),
            trailing: teto == null ? const Icon(Icons.chevron_right) : null,
            onTap: teto == null ? () => ConfigPage.definirTeto(context) : null,
          ),
        ]),
      ),
    );
  }

  /// Mês exibido no cartão e nas categorias: 0 = atual, -1 = anterior...
  int _desloc = 0;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final hoje = DateTime.now();
    final (valor, metodo) = previsao(store.compras, hoje);
    final visto = DateTime(hoje.year, hoje.month + _desloc);
    final mesAtual = _desloc == 0;
    final mes = gastoDoMes(store.compras, visto);
    // volta até o mês da primeira compra, no máximo a janela da previsão
    // (uma data absurda de backup não cria anos de meses vazios)
    final primeiro = store.compras.isEmpty
        ? 0
        : store.compras
            .map((c) =>
                (c.data.year - hoje.year) * 12 + c.data.month - hoje.month)
            .reduce(min);
    // para a frente: até o mês da última parcela já lançada (no máximo o
    // número de parcelas aceito, contra datas absurdas de backup)
    final ultimo = store.compras.isEmpty
        ? 0
        : store.compras
            .map((c) =>
                (c.data.year - hoje.year) * 12 + c.data.month - hoje.month)
            .reduce(max);
    final podeVoltar = _desloc > max(primeiro, -janelaMeses);
    final podeAvancar = _desloc < ultimo.clamp(0, maxParcelas);
    final futuro = _desloc > 0;
    void irPara(int d) => setState(() => _desloc = d);
    final teto = store.teto;
    // opcional: os testes montam o app sem ele
    final fundo = context.watch<Fundo?>();
    final privacidade = context.watch<Privacidade?>();
    final imagem = fundo?.arquivo;
    final tema = Theme.of(context).textTheme;
    final lista = insightsDe(store, hoje, valorPrevisto: valor);
    final nInsights = lista.length;
    // destaque: o mais urgente que o cartão do mês ainda não mostra
    final destaque = lista.where((i) => !i.noCartao).firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Mês que Vem'), actions: [
        if (privacidade != null)
          IconButton(
            tooltip:
                privacidade.ocultos ? 'Mostrar valores' : 'Ocultar valores',
            icon: Icon(privacidade.ocultos
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined),
            onPressed: privacidade.alternar,
          ),
        IconButton(
          tooltip: 'Gráficos',
          icon: const Icon(Icons.bar_chart),
          onPressed: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => GraficosPage(visto))),
        ),
        // contador como o de notificações: some quando não há insight
        IconButton(
          tooltip: 'Insights',
          icon: Badge(
            label: Text('$nInsights'),
            isLabelVisible: nInsights > 0,
            child: const Icon(Icons.lightbulb_outline),
          ),
          onPressed: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => const InsightsPage())),
        ),
      ]),
      // a ação mais frequente do app, a um toque
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null, // há outro botão flutuante na aba Gastos
        icon: const Icon(Icons.add),
        label: const Text('Gasto'),
        onPressed: () => ComprasPage.formulario(context),
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          image: imagem == null
              ? null
              // translúcida (o usuário escolhe quanto), para o texto
              // continuar legível
              : DecorationImage(
                  image: FileImage(imagem),
                  fit: BoxFit.cover,
                  opacity: fundo!.opacidade),
        ),
        // rolável: com fonte grande o conteúdo pode não caber na tela;
        // embaixo, espaço para o botão "+ Gasto" não cobrir a última linha
        child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            children: store.compras.isEmpty
                ? [_boasVindas(context, teto)]
                : [
                    // o que se acompanha no dia a dia vem primeiro: o mês atual;
                    // setas ou deslizar o cartão mostram os meses anteriores
                    GestureDetector(
                      onHorizontalDragEnd: (d) {
                        final v = d.primaryVelocity ?? 0;
                        if (v > 300 && podeVoltar) irPara(_desloc - 1);
                        if (v < -300 && podeAvancar) irPara(_desloc + 1);
                      },
                      child: Card(
                        key: const Key('cartaoMes'),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(children: [
                            Row(children: [
                              IconButton(
                                icon: const Icon(Icons.chevron_left),
                                tooltip: 'Mês anterior',
                                onPressed: podeVoltar
                                    ? () => irPara(_desloc - 1)
                                    : null,
                              ),
                              Expanded(
                                child: Text(
                                    '${meses[visto.month - 1]} de ${visto.year}',
                                    textAlign: TextAlign.center,
                                    style: tema.titleMedium),
                              ),
                              IconButton(
                                icon: const Icon(Icons.chevron_right),
                                tooltip: 'Próximo mês',
                                onPressed: podeAvancar
                                    ? () => irPara(_desloc + 1)
                                    : null,
                              ),
                            ]),
                            Text(
                                mesAtual
                                    ? 'Gasto até agora'
                                    : futuro
                                        ? 'Já lançado no mês'
                                        : 'Gasto no mês',
                                textAlign: TextAlign.center),
                            Text(fmtValor(mes.total),
                                textAlign: TextAlign.center,
                                style: tema.displaySmall),
                            if (teto != null) ...[
                              Text('Teto: ${fmtValor(teto)}',
                                  textAlign: TextAlign.center,
                                  style: tema.titleMedium
                                      ?.copyWith(color: corTeto)),
                              HomePage._barraTeto(context, mes.total, teto,
                                  mesAtual ? hoje : null),
                              const SizedBox(height: 8),
                              if (mes.total > teto)
                                Text(
                                    '${mesAtual ? 'Teto estourado' : futuro ? 'Passa do teto' : 'Passou do teto'}'
                                    ' em ${fmtValor(mes.total - teto)}',
                                    textAlign: TextAlign.center,
                                    style: tema.titleSmall
                                        ?.copyWith(color: corAcima))
                              else if (mesAtual)
                                Text(
                                    'Pode gastar '
                                    '${fmtValor(porDiaAteOFim(mes.total, teto, hoje))} '
                                    'por dia até o fim do mês',
                                    textAlign: TextAlign.center,
                                    style: tema.titleSmall)
                              else if (futuro)
                                Text(
                                    'Sobram ${fmtValor(teto - mes.total)} do teto',
                                    textAlign: TextAlign.center,
                                    style: tema.titleSmall)
                              else
                                Text(
                                    'Ficou ${fmtValor(teto - mes.total)} abaixo do '
                                    'teto',
                                    textAlign: TextAlign.center,
                                    style: tema.titleSmall),
                            ],
                          ]),
                        ),
                      ),
                    ),
                    if (mesAtual && destaque != null)
                      Card(
                        key: const Key('insightDestaque'),
                        child: ListTile(
                          leading: destaque.alerta
                              ? const Icon(Icons.warning_amber, color: corAcima)
                              : const Icon(Icons.lightbulb_outline),
                          title: Text(destaque.texto),
                          // o toque no card abre os gastos do aviso; os outros
                          // insights têm botão próprio (antes "+2" confundia)
                          subtitle: nInsights > 1
                              ? Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton(
                                    style: TextButton.styleFrom(
                                        padding: EdgeInsets.zero),
                                    onPressed: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                            builder: (_) =>
                                                const InsightsPage())),
                                    child: Text(
                                        'Ver todos os $nInsights insights'),
                                  ),
                                )
                              : null,
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => abrirInsight(context, destaque),
                        ),
                      ),
                    Card(
                      child: ListTile(
                        title: const Text('Previsão para o mês que vem'),
                        subtitle: Text(fmtValor(valor), style: tema.titleLarge),
                        trailing: IconButton(
                          icon: const Icon(Icons.info_outline),
                          tooltip: 'Como é calculada',
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Como é calculada'),
                              content: Text('Método: $metodo.\n\nO método muda '
                                  'conforme o histórico de meses cresce.'),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: const Text('OK')),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    HomePage._secao(context, store, 'Por categoria',
                        TipoCategoria.compra, mes.porCategoria, visto),
                    HomePage._secao(context, store, 'Por evento',
                        TipoCategoria.evento, mes.porEvento, visto),
                    HomePage._secaoGastador(context, store, visto),
                  ]),
      ),
    );
  }
}
