import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:compras/core/format.dart';
import 'package:compras/data/compra.dart';
import 'package:compras/data/divisao.dart';
import 'package:compras/data/gastador.dart';
import 'package:compras/data/repositorio.dart';
import 'package:compras/features/previsao/home_page.dart';
import 'package:compras/features/previsao/resumo.dart';
import 'package:compras/state/store.dart';
import 'store_test.dart' show RepositorioMemoria;

void main() {
  late RepositorioMemoria repo;
  late Store store;
  const t = TipoCategoria.compra;
  setUp(() async {
    repo = RepositorioMemoria();
    store = Store(repo);
    await store.carregar();
  });

  test('dados v2 (sem os campos novos) abrem sem limites, gastadores e teto',
      () {
    final d = Dados.deTexto('{"versao": 2, "compras": [{"id": "a", '
        '"data": "2026-09-01T00:00:00.000", "valor": 5}], '
        '"catCompra": ["Lazer"], "catEvento": []}');
    expect(d.compras.single.gastador, '');
    expect(d.limCompra, isEmpty);
    expect(d.gastadores, isEmpty);
    expect(d.teto, isNull);
  });

  test('backup leva limites, gastadores, gastador da compra e teto', () async {
    final g = Gastador('Ana', DateTime(2015, 3, 4), Sexo.f);
    await store.salvarGastador(g);
    await store.adicionarCategoria(t, 'Padaria', limite: 200);
    await store.salvarCompra(Compra(DateTime(2026, 9, 1), 7, gastador: g.id));
    await store.definirTeto(3000);

    final d = Dados.deTexto(await store.exportar());
    expect(jsonDecode(await store.exportar())['versao'], versaoAtual);
    expect(d.limCompra, {'Padaria': 200});
    expect(d.gastadores.single.toJson(), g.toJson());
    expect(d.compras.single.gastador, g.id);
    expect(d.teto, 3000);
  });

  test('limite segue a categoria renomeada e some com ela', () async {
    await store.editarCategoria(t, 'Lazer', 'Diversão', 150);
    expect(store.limite(t, 'Diversão'), 150);
    expect(store.limite(t, 'Lazer'), isNull);
    await store.removerCategoria(t, 'Diversão');
    expect(repo.dados.limCompra, isEmpty);
  });

  test('mudar só o limite salva; nada mudou não salva', () async {
    await store.editarCategoria(t, 'Lazer', 'Lazer', 100);
    expect(store.limite(t, 'Lazer'), 100);
    final n = repo.salvamentos;
    await store.editarCategoria(t, 'Lazer', 'Lazer', 100);
    expect(repo.salvamentos, n);
  });

  test('gastador sem id ou com id vazio ganha id fixo (não colide com Todos)',
      () {
    String b() => '{"versao": 3, "compras": [], "catCompra": [], '
        '"catEvento": [], "gastadores": ['
        '{"id": "", "nome": "Ana", "aniversario": "2015-03-04T00:00:00.000", "sexo": "F"},'
        '{"nome": "Bia", "aniversario": "2010-01-01T00:00:00.000", "sexo": "O"}]}';
    final ids = Dados.deTexto(b()).gastadores.map((g) => g.id).toList();
    expect(ids, ['gastador-0', 'gastador-1']);
    expect(ids, isNot(contains('')), reason: "'' é o valor de \"Todos\"");
    expect(Dados.deTexto(b()).gastadores.map((g) => g.id), ids,
        reason: 'mesmo id a cada leitura');
    final semNome = Dados.deTexto('{"versao": 3, "compras": [], '
        '"catCompra": [], "catEvento": [], "gastadores": ['
        '{"id": "x", "nome": "  ", "aniversario": "2015-03-04T00:00:00.000", '
        '"sexo": "F"}]}');
    expect(semNome.gastadores.single.nome, 'Sem nome');
  });

  test('limite inválido ou de categoria inexistente no backup', () {
    String b(String lim) => '{"versao": 3, "compras": [], "catCompra": '
        '["Lazer"], "catEvento": [], "limCompra": $lim}';
    expect(() => Dados.deTexto(b('{"Lazer": -1}')), throwsFormatException);
    expect(Dados.deTexto(b('{"Sumiu": 10, " Lazer ": 5}')).limCompra,
        {'Lazer': 5});
  });

  test('excluir gastador passa as compras dele para Todos', () async {
    final g = Gastador('Bia', DateTime(2010), Sexo.outro);
    await store.salvarGastador(g);
    await store.salvarCompra(Compra(DateTime(2026, 9, 1), 7, gastador: g.id));
    expect(store.nomeGastador(g.id), 'Bia');
    await store.removerGastador(g.id);
    expect(store.gastadores, isEmpty);
    expect(store.compras.single.gastador, '');
    expect(store.nomeGastador(g.id), 'Todos');
  });

  test('teto: define e remove', () async {
    await store.definirTeto(2500);
    expect(store.teto, 2500);
    await store.definirTeto(null);
    expect(store.teto, isNull);
    expect(repo.dados.teto, isNull);
  });

  test('gastoDoMes conta só o mês atual', () {
    final r = gastoDoMes([
      Compra(DateTime(2026, 9, 2), 10, categoria: 'Lazer', evento: 'Natal'),
      Compra(DateTime(2026, 9, 30), 5, categoria: 'Lazer'),
      Compra(DateTime(2026, 8, 31), 100, categoria: 'Lazer'),
    ], DateTime(2026, 9, 15));
    expect(r.total, 15);
    expect(r.porCategoria['Lazer'], 15);
    expect(r.porEvento['Natal'], 10);
  });

  testWidgets('home: teto em azul, limite em azul claro e vermelho se passou',
      (tester) async {
    // tela alta: a home é uma lista preguiçosa, só monta o que aparece
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final hoje = DateTime.now();
    // fora do relógio falso do teste (senão a fila do Store não anda)
    await tester.runAsync(() async {
      await store.adicionarCategoria(t, 'Padaria', limite: 50);
      await store.editarCategoria(t, 'Lazer', 'Lazer', 10);
      await store.salvarCompra(Compra(hoje, 20, categoria: 'Padaria'));
      await store.salvarCompra(Compra(hoje, 30, categoria: 'Lazer'));
      await store.definirTeto(1000);
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: store, child: const MaterialApp(home: HomePage())));
    await abrirPaineis(tester);

    Color? cor(String texto) =>
        tester.widget<Text>(find.text(texto)).style?.color;
    expect(cor('Teto: R\$ 1.000,00'), corTeto);
    expect(cor('Limite: R\$ 50,00'), corLimite);
    expect(cor('Limite: R\$ 10,00'), corAcima);
    // além da cor, texto: quem não distingue vermelho também percebe
    expect(find.text(' acima do limite'), findsOneWidget);
  });

  testWidgets('home: sem teto cadastrado não mostra a linha', (tester) async {
    // com uma compra, para sair das boas-vindas (que convidam a definir o teto)
    await tester.runAsync(() => store.salvarCompra(Compra(DateTime.now(), 10)));
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: store, child: const MaterialApp(home: HomePage())));
    expect(find.textContaining('Teto'), findsNothing);
  });

  testWidgets('home: cartão do mês mostra teto estourado; ⓘ explica a previsão',
      (tester) async {
    await tester.runAsync(() async {
      await store.definirTeto(100);
      await store.salvarCompra(Compra(DateTime.now(), 150));
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: store, child: const MaterialApp(home: HomePage())));
    expect(
        find.descendant(
            of: find.byKey(const Key('cartaoMes')),
            matching: find.text('Teto estourado em R\$ 50,00')),
        findsOneWidget);
    await tester.tap(find.byTooltip('Como é calculada'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Método:'), findsOneWidget);
  });

  testWidgets(
      'home: categorias por gasto, zeradas recolhidas, eventos sem '
      'gasto somem', (tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final hoje = DateTime.now();
    await tester.runAsync(() async {
      await store.salvarCompra(Compra(hoje, 10, categoria: 'Lazer'));
      await store.salvarCompra(
          Compra(hoje, 90, categoria: 'Transporte', evento: 'Viagem'));
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: store, child: const MaterialApp(home: HomePage())));
    await abrirPaineis(tester);

    // maior gasto primeiro
    expect(tester.getTopLeft(find.text('Transporte')).dy,
        lessThan(tester.getTopLeft(find.text('Lazer')).dy));
    // zeradas recolhidas até tocar
    expect(find.text('Alimentação'), findsNothing);
    await tester.tap(find.text('Sem gasto no mês (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Alimentação'), findsOneWidget);
    // eventos: só o que teve gasto
    expect(find.text('Viagem'), findsOneWidget);
    expect(find.text('Natal'), findsNothing);
  });

  testWidgets('home: 3 painéis sanfona; por gastador abre os gastos',
      (tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final hoje = DateTime.now();
    final ana = Gastador('Ana', DateTime(2015), Sexo.f);
    final bia = Gastador('Bia', DateTime(2010), Sexo.f);
    await tester.runAsync(() async {
      await store.salvarGastador(ana);
      await store.salvarGastador(bia);
      await store.salvarCompra(Compra(hoje, 20, gastador: bia.id));
      await store.salvarCompra(Compra(hoje, 30, gastador: ana.id));
      await store.salvarCompra(Compra(hoje, 10, descricao: 'pão'));
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: store, child: const MaterialApp(home: HomePage())));
    await abrirPaineis(tester);

    for (final t in ['Por categoria', 'Por evento', 'Por gastador']) {
      expect(find.text(t), findsOneWidget);
    }
    // evento sem gasto: painel fica, vazio
    expect(find.text('Nenhum gasto no mês'), findsOneWidget);
    expect(find.text(fmtValor(30)), findsOneWidget);
    expect(find.text(fmtValor(20)), findsOneWidget);
    expect(find.text('Todos'), findsOneWidget);
    // maior primeiro
    expect(tester.getTopLeft(find.text('Ana')).dy,
        lessThan(tester.getTopLeft(find.text('Bia')).dy));

    await tester.tap(find.text('Ana'));
    await tester.pumpAndSettle();
    expect(find.text('1 gasto · ${fmtValor(30)}'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Todos'));
    await tester.pumpAndSettle();
    expect(find.text('1 gasto · ${fmtValor(10)}'), findsOneWidget);
    expect(find.text('pão'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // fecha a sanfona
    await tester.tap(find.text('Por gastador'));
    await tester.pumpAndSettle();
    expect(find.text('Ana'), findsNothing);
  });

  testWidgets('home: setas e deslizar mostram meses anteriores',
      (tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final hoje = DateTime.now();
    final anterior = DateTime(hoje.year, hoje.month - 1, 10);
    await tester.runAsync(() async {
      await store.definirTeto(50);
      await store.salvarCompra(Compra(anterior, 100));
      await store.salvarCompra(Compra(hoje, 10));
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: store, child: const MaterialApp(home: HomePage())));
    IconButton seta(String dica) => tester.widget<IconButton>(find.ancestor(
        of: find.byTooltip(dica), matching: find.byType(IconButton)));
    String nome(DateTime d) => '${meses[d.month - 1]} de ${d.year}';

    expect(find.text(nome(hoje)), findsOneWidget);
    expect(find.text('Gasto até agora'), findsOneWidget);
    expect(seta('Próximo mês').onPressed, isNull, reason: 'não há futuro');

    await tester.tap(find.byTooltip('Mês anterior'));
    await tester.pump();
    expect(find.text(nome(anterior)), findsOneWidget);
    expect(find.text('Gasto no mês'), findsOneWidget);
    expect(find.text('Passou do teto em R\$ 50,00'), findsOneWidget);
    expect(seta('Mês anterior').onPressed, isNull,
        reason: 'antes da primeira compra não há o que ver');

    // deslizar para a esquerda volta ao mês atual
    await tester.fling(
        find.byKey(const Key('cartaoMes')), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text(nome(hoje)), findsOneWidget);
  });

  testWidgets('home: avança até o mês da última parcela', (tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final hoje = DateTime.now();
    await tester.runAsync(() async {
      await store.definirTeto(50);
      await store
          .salvarCompras(gerarGastos(data: hoje, total: 90, parcelas: 3));
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: store, child: const MaterialApp(home: HomePage())));
    IconButton seta(String dica) => tester.widget<IconButton>(find.ancestor(
        of: find.byTooltip(dica), matching: find.byType(IconButton)));
    String nome(DateTime d) => '${meses[d.month - 1]} de ${d.year}';

    for (final i in [1, 2]) {
      expect(seta('Próximo mês').onPressed, isNotNull, reason: 'parcela $i');
      await tester.tap(find.byTooltip('Próximo mês'));
      await tester.pump();
      expect(
          find.text(nome(DateTime(hoje.year, hoje.month + i))), findsOneWidget);
      expect(find.text('Já lançado no mês'), findsOneWidget);
      expect(find.text('Sobram R\$ 20,00 do teto'), findsOneWidget);
    }
    expect(seta('Próximo mês').onPressed, isNull, reason: 'última parcela');
  });
}

/// Os painéis da Home começam fechados: abre os três.
Future<void> abrirPaineis(WidgetTester tester) async {
  await tester.pumpAndSettle();
  for (final t in ['Por categoria', 'Por evento', 'Por gastador']) {
    await tester.tap(find.text(t));
    await tester.pumpAndSettle();
  }
}
