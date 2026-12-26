import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:compras/data/compra.dart';
import 'package:compras/data/gastador.dart';
import 'package:compras/data/repositorio.dart';
import 'package:compras/features/compras/compras_page.dart';
import 'package:compras/state/store.dart';
import 'store_test.dart' show RepositorioMemoria;

Future<(Store, RepositorioMemoria)> abrir(WidgetTester tester,
    {List<Compra> compras = const []}) async {
  final repo = RepositorioMemoria()..dados.compras.addAll(compras);
  final store = Store(repo);
  await store.carregar();
  await tester.pumpWidget(ChangeNotifierProvider.value(
      value: store, child: const MaterialApp(home: ComprasPage())));
  return (store, repo);
}

Future<void> preencherESalvar(WidgetTester tester, String valor) async {
  await tester.enterText(find.widgetWithText(TextField, 'Valor (R\$)'), valor);
  await tester.tap(find.text('Salvar'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('valor em pt-BR com milhar é salvo', (tester) async {
    final (store, _) = await abrir(tester);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await preencherESalvar(tester, '1.234,56');
    expect(store.compras.single.valor, 1234.56);
  });

  testWidgets('valor inválido mostra o motivo e não salva', (tester) async {
    final (store, repo) = await abrir(tester);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    for (final (v, msg) in [
      ('NaN', 'Use só números, ponto ou vírgula'),
      ('Infinity', 'Use só números, ponto ou vírgula'),
      ('0', 'Informe um valor maior que zero'),
      ('', 'Informe o valor'),
      ('1.250', 'Ambíguo: para milhar escreva 1.250,00; para centavos, 1,25'),
      ('0,125', 'Use no máximo 2 casas decimais'),
    ]) {
      await preencherESalvar(tester, v);
      expect(find.text(msg), findsOneWidget, reason: v);
      expect(find.text('Novo gasto'), findsOneWidget, reason: v);
    }
    expect(store.compras, isEmpty);
    expect(repo.salvamentos, 0);
  });

  testWidgets('o erro some ao corrigir o valor', (tester) async {
    await abrir(tester);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await preencherESalvar(tester, '1.250');
    expect(find.textContaining('Ambíguo'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, 'Valor (R\$)'), '1.250,00');
    await tester.pump();
    expect(find.textContaining('Ambíguo'), findsNothing);
  });

  testWidgets('cancelar não salva nada', (tester) async {
    final (store, repo) = await abrir(tester);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Valor (R\$)'), '10');
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(store.compras, isEmpty);
    expect(repo.salvamentos, 0);
  });

  testWidgets('editar compra de 1999 abre o seletor de data sem erro',
      (tester) async {
    await abrir(tester, compras: [Compra(DateTime(1999, 12, 31), 10)]);
    await tester.tap(find.text('Gasto'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.calendar_today));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('falha ao salvar: avisa e a lista não mostra a compra',
      (tester) async {
    final (store, repo) = await abrir(tester);
    repo.falhaAoSalvar = const FalhaAoSalvar('disco cheio');
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await preencherESalvar(tester, '10');

    expect(find.text('Não foi possível salvar: disco cheio'), findsOneWidget);
    expect(store.compras, isEmpty);
    expect(find.text('Toque em + para adicionar'), findsOneWidget);
  });

  testWidgets('falha ao excluir: avisa e a compra continua', (tester) async {
    final (store, repo) =
        await abrir(tester, compras: [Compra(DateTime.now(), 10)]);
    repo.falhaAoSalvar = const FalhaAoSalvar('disco cheio');
    await tester.tap(find.byTooltip('Excluir'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Não foi possível excluir'), findsOneWidget);
    expect(find.text('Gasto excluído'), findsNothing);
    expect(store.compras.length, 1);
  });

  testWidgets('erro inesperado: avisa e também reporta como defeito',
      (tester) async {
    final (store, repo) = await abrir(tester);
    repo.falhaAoSalvar = StateError('bug');
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await preencherESalvar(tester, '10');

    expect(tester.takeException(), isA<StateError>());
    expect(find.textContaining('Não foi possível salvar'), findsOneWidget);
    expect(store.compras, isEmpty);
  });

  testWidgets(
      'editar sem mexer no valor mantém o original, mesmo fora da regra',
      (tester) async {
    for (final original in [0.004, 2e12, -5.0]) {
      final (store, _) = await abrir(tester,
          compras: [Compra(DateTime(2026, 9, 1), original, descricao: 'X')]);
      await tester.tap(find.text('X'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Descrição'), 'Y');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(store.compras.single.valor, original, reason: '$original');
      expect(store.compras.single.descricao, 'Y');
    }
  });

  testWidgets('lista longa monta só as linhas visíveis', (tester) async {
    await abrir(tester, compras: [
      for (var i = 0; i < 500; i++) Compra(DateTime(2026, 9, 1), i + 1.0)
    ]);
    expect(find.byType(ListTile).evaluate().length, lessThan(50));
  });

  testWidgets('parcelado e dividido: 3x entre 2 gastadores = 6 gastos',
      (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 1200 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final repo = RepositorioMemoria()
      ..dados.gastadores.addAll([
        Gastador('Ana', DateTime(1990), Sexo.f, id: 'a'),
        Gastador('Bia', DateTime(1992), Sexo.f, id: 'b'),
      ]);
    final store = Store(repo);
    await store.carregar();
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: store, child: const MaterialApp(home: ComprasPage())));
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Parcelas (1 a 48)'), '3');
    await tester.tap(find.text('Ana'));
    await tester.tap(find.text('Bia'));
    await preencherESalvar(tester, '300');
    expect(store.compras.length, 6);
    expect(store.compras.every((c) => c.valor == 50), isTrue);
    expect(store.compras.map((c) => c.gastador).toSet(), {'a', 'b'});
    expect(repo.salvamentos, 1); // uma gravação só
  });

  testWidgets('parcelas inválidas mostram o erro e não salvam', (tester) async {
    final (store, _) = await abrir(tester);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Parcelas (1 a 48)'), '49');
    await preencherESalvar(tester, '10');
    expect(find.text('Informe de 1 a 48'), findsOneWidget);
    expect(store.compras, isEmpty);
  });

  testWidgets('editar um gasto não mostra parcelas nem checkboxes',
      (tester) async {
    await abrir(tester, compras: [Compra(DateTime(2026, 9, 1), 10, descricao: 'X')]);
    await tester.tap(find.text('X'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Parcelas'), findsNothing);
    expect(find.byType(CheckboxListTile), findsNothing);
  });

  testWidgets('"Todos" marca todos os gastadores e rateia entre eles',
      (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 1400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final repo = RepositorioMemoria()
      ..dados.gastadores.addAll([
        Gastador('Ana', DateTime(1990), Sexo.f, id: 'a'),
        Gastador('Bia', DateTime(1992), Sexo.f, id: 'b'),
        Gastador('Caio', DateTime(1994), Sexo.m, id: 'c'),
      ]);
    final store = Store(repo);
    await store.carregar();
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: store, child: const MaterialApp(home: ComprasPage())));
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    bool? marcado(String t) => tester
        .widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, t))
        .value;
    await tester.tap(find.text('Todos'));
    await tester.pump();
    expect([for (final n in ['Ana', 'Bia', 'Caio']) marcado(n)],
        [true, true, true]);
    await tester.tap(find.text('Bia'));
    await tester.pump();
    expect(marcado('Todos'), isNull, reason: 'parte marcada: traço');
    await tester.tap(find.text('Todos')); // completa
    await tester.pump();
    await tester.tap(find.text('Todos')); // desmarca todos
    await tester.pump();
    expect(marcado('Ana'), isFalse);
    await tester.tap(find.text('Todos'));
    await tester.enterText(
        find.widgetWithText(TextField, 'Parcelas (1 a 48)'), '2');
    await preencherESalvar(tester, '60');
    expect(store.compras.length, 6);
    expect(store.compras.every((c) => c.valor == 10), isTrue);
    expect(store.compras.map((c) => c.gastador).toSet(), {'a', 'b', 'c'});
  });

  testWidgets('pesquisa por nome e gastador, e limpar volta tudo',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ana = Gastador('Ana', DateTime(2015), Sexo.f);
    final repo = RepositorioMemoria()
      ..dados.gastadores.add(ana)
      ..dados.compras.addAll([
        Compra(DateTime(2026, 3, 1), 10, descricao: 'Pão', gastador: ana.id),
        Compra(DateTime(2026, 3, 2), 7, descricao: 'pão doce'),
        Compra(DateTime(2026, 3, 3), 40, descricao: 'Cinema'),
      ]);
    final store = Store(repo);
    await store.carregar();
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: store, child: const MaterialApp(home: ComprasPage())));

    await tester.tap(find.byTooltip('Pesquisar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nome'), 'pao');
    await tester.pump();
    expect(find.text('Cinema'), findsNothing);
    expect(find.textContaining('2 gastos'), findsOneWidget);

    await tester.tap(find.text('Qualquer gastador'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana').last);
    await tester.pumpAndSettle();
    expect(find.text('pão doce'), findsNothing);
    expect(find.textContaining('1 gasto ·'), findsOneWidget);

    await tester.tap(find.text('Limpar filtros'));
    await tester.pumpAndSettle();
    expect(find.text('Cinema'), findsOneWidget);
    expect(find.text('pão doce'), findsOneWidget);
  });

  testWidgets('gasto novo: valor primeiro, já com o foco', (tester) async {
    await abrir(tester);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    final valor = find.widgetWithText(TextField, 'Valor (R\$)');
    final desc = find.widgetWithText(TextField, 'Descrição');
    expect(tester.widget<TextField>(valor).autofocus, isTrue);
    expect(tester.getTopLeft(valor).dy,
        lessThan(tester.getTopLeft(desc).dy));
  });

  testWidgets('descrição sugere e traz categoria e gastador da última vez',
      (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 1200 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final repo = RepositorioMemoria()
      ..dados.gastadores.add(Gastador('Ana', DateTime(1990), Sexo.f, id: 'a'))
      ..dados.compras.add(Compra(DateTime(2026, 9, 1), 8,
          descricao: 'Café', categoria: 'Lazer', gastador: 'a'));
    final store = Store(repo);
    await store.carregar();
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: store, child: const MaterialApp(home: ComprasPage())));
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Descrição'), 'caf');
    await tester.pumpAndSettle();
    // a sugestão fica por cima da lista de gastos (que também tem "Café")
    await tester.tap(find.widgetWithText(ListTile, 'Café').last);
    await tester.pumpAndSettle();
    await preencherESalvar(tester, '9');

    final novo = store.compras.firstWhere((c) => c.valor == 9);
    expect(novo.descricao, 'Café');
    expect(novo.categoria, 'Lazer');
    expect(novo.gastador, 'a');
  });

  testWidgets('repetir último copia o lançamento com a data de hoje',
      (tester) async {
    final antigo = Compra(DateTime(2026, 1, 5), 12.5,
        descricao: 'Padaria', categoria: 'Alimentação');
    final (store, _) = await abrir(tester, compras: [antigo]);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Repetir último'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    expect(store.compras.length, 2);
    final novo = store.compras.firstWhere((c) => c.id != antigo.id);
    expect((novo.descricao, novo.valor, novo.categoria),
        ('Padaria', 12.5, 'Alimentação'));
    final hoje = DateTime.now();
    expect((novo.data.year, novo.data.month, novo.data.day),
        (hoje.year, hoje.month, hoje.day));
  });

  testWidgets('gasto dividido vira resumo com total e abre o rateio',
      (tester) async {
    final (store, _) = await abrir(tester, compras: [
      Compra(DateTime(2026, 3, 1), 30, id: '1000000000-0', descricao: 'Pizza'),
      Compra(DateTime(2026, 3, 5), 25,
          id: '2000000000-0', descricao: 'Feira', gastador: 'ana'),
      Compra(DateTime(2026, 3, 5), 15,
          id: '2000000001-1', descricao: 'Feira', gastador: 'caio'),
    ]);
    await tester.runAsync(() async {
      for (final (n, id) in [('Ana', 'ana'), ('Caio', 'caio')]) {
        await store.salvarGastador(
            Gastador(n, DateTime(1990), Sexo.values.first, id: id));
      }
    });
    await tester.pumpAndSettle();
    expect(find.text('Feira'), findsOneWidget);
    expect(find.textContaining('dividido entre 2'), findsOneWidget);
    expect(find.text('R\$ 40,00'), findsOneWidget);

    await tester.tap(find.text('Feira'));
    await tester.pumpAndSettle();
    expect(find.text('R\$ 25,00'), findsOneWidget);
    expect(find.text('R\$ 15,00'), findsOneWidget);
    expect(find.textContaining('Ana'), findsOneWidget);

    // ordem: Feira (dia 5) antes de Pizza (dia 1); o botão inverte
    double y(String t) => tester.getTopLeft(find.text(t).first).dy;
    expect(y('Feira'), lessThan(y('Pizza')));
    await tester.tap(find.byIcon(Icons.arrow_downward));
    await tester.pumpAndSettle();
    expect(y('Pizza'), lessThan(y('Feira')));
  });
}
