import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:compras/data/compra.dart';
import 'package:compras/data/familia.dart';
import 'package:compras/data/gastador.dart';
import 'package:compras/data/repositorio.dart';
import 'package:compras/features/backup/backup_page.dart';
import 'package:compras/features/familia/familia_page.dart';
import 'package:compras/state/store.dart';
import 'store_test.dart' show RepositorioMemoria;

void main() {
  final dia = DateTime(2026, 9, 10);
  final anaLa = Gastador('ANA', DateTime(1990), Sexo.f, id: 'ana-la');
  final caio = Gastador('Caio', DateTime(2010), Sexo.m, id: 'caio-la');

  Dados central() => Dados.padrao()
    ..gastadores.add(Gastador('Ána', DateTime(1990), Sexo.f, id: 'ana-aqui'))
    ..compras.add(Compra(dia, 5, id: '100-0', descricao: 'já estava'));

  test('junta os novos, ignora os repetidos e traduz o gastador pelo nome', () {
    final d = central();
    final p = lerPacote(pacoteDe([
      Compra(dia, 5, id: '100-0', descricao: 'editado lá'), // repetido
      Compra(dia, 30, id: '200-0', descricao: 'Feira', gastador: 'ana-la'),
      Compra(dia, 40,
          id: '201-0',
          descricao: 'Cinema',
          categoria: 'Cinema e teatro',
          evento: 'Férias',
          gastador: 'caio-la'),
    ], [anaLa, caio]));

    final r = juntarPacote(d, p);
    expect((r.novos, r.repetidos), (2, 1));
    expect(r.gastadoresNovos, ['Caio']);
    // o central manda: o repetido não foi trocado
    expect(d.compras.firstWhere((c) => c.id == '100-0').descricao, 'já estava');
    expect(d.compras.firstWhere((c) => c.id == '200-0').gastador, 'ana-aqui');
    expect(d.compras.firstWhere((c) => c.id == '201-0').gastador, 'caio-la');
    expect(d.gastadores.map((g) => g.nome), ['Ána', 'Caio']);
    // categoria e evento novos aparecem nos painéis
    expect(d.catCompra, contains('Cinema e teatro'));
    expect(d.catEvento, contains('Férias'));
  });

  test('receber de novo o mesmo pacote não muda nada', () {
    final d = central();
    final p = lerPacote(pacoteDe(
        [Compra(dia, 30, id: '200-0', gastador: 'caio-la')], [caio]));
    juntarPacote(d, p);
    final r = juntarPacote(d, p);
    expect((r.novos, r.repetidos), (0, 1));
    expect(r.gastadoresNovos, isEmpty);
    expect(d.gastadores.where((g) => g.nome == 'Caio').length, 1);
  });

  test('lerPacote recusa backup e lixo; ehPacote distingue', () {
    final backup = '{"versao": 4, "compras": [], "catCompra": [], '
        '"catEvento": []}';
    expect(() => lerPacote(backup),
        throwsA(isA<FormatException>().having(
            (e) => e.message, 'msg', contains('Config → Backup'))));
    expect(() => lerPacote('[1]'), throwsFormatException);
    expect(() => lerPacote('{"pacote": 1}'), throwsFormatException);
    expect(ehPacote(pacoteDe([], [])), isTrue);
    expect(ehPacote(backup), isFalse);
    expect(ehPacote('não é json'), isFalse);
  });

  group('tela', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<Store> montar(WidgetTester tester, RepositorioMemoria repo,
        {AbrirArquivo? abrir, void Function(String)? enviado}) async {
      final store = Store(repo);
      await tester.runAsync(store.carregar);
      await tester.pumpWidget(ChangeNotifierProvider.value(
          value: store,
          child: MaterialApp(
              home: FamiliaPage(
                  abrirArquivo: abrir ?? () async => null,
                  compartilhar: (_, texto) async => enviado?.call(texto)))));
      await tester.pumpAndSettle();
      return store;
    }

    testWidgets('envia só os novos e marca depois de confirmar',
        (tester) async {
      String? arquivo;
      final store = await montar(
          tester,
          RepositorioMemoria()
            ..dados.compras.addAll([
              Compra(dia, 1, descricao: 'a'),
              Compra(dia, 2, descricao: 'b'),
            ]),
          enviado: (t) => arquivo = t);
      await tester.tap(find.text('Enviar meus gastos novos (2)'));
      await tester.pumpAndSettle();
      expect(lerPacote(arquivo!).compras.length, 2);

      await tester.tap(find.text('Sim, marcar 2 como enviados'));
      await tester.pumpAndSettle();
      expect(find.text('Nada novo para enviar'), findsOneWidget);

      await tester.runAsync(
          () => store.salvarCompra(Compra(DateTime.now(), 3, descricao: 'c')));
      await tester.pumpAndSettle();
      expect(find.text('Enviar meus gastos novos (1)'), findsOneWidget);
    });

    testWidgets('id com relógio adiantado não esconde os gastos seguintes',
        (tester) async {
      final store = await montar(
          tester,
          RepositorioMemoria()
            ..dados.compras.add(Compra(dia, 1, id: '9999999999999999-0')));
      await tester.tap(find.text('Enviar meus gastos novos (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sim, marcar 1 como enviados'));
      await tester.pumpAndSettle();

      await tester.runAsync(
          () => store.salvarCompra(Compra(DateTime.now(), 3, descricao: 'c')));
      await tester.pumpAndSettle();
      // o do futuro continua novo, e o lançado agora também
      expect(find.text('Enviar meus gastos novos (2)'), findsOneWidget);
    });

    testWidgets('"Ainda não" deixa os gastos como novos', (tester) async {
      await montar(tester,
          RepositorioMemoria()..dados.compras.add(Compra(dia, 1)));
      await tester.tap(find.text('Enviar meus gastos novos (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ainda não'));
      await tester.pumpAndSettle();
      expect(find.text('Enviar meus gastos novos (1)'), findsOneWidget);
    });

    testWidgets('recebe: mostra a prévia e junta ao confirmar',
        (tester) async {
      final texto = pacoteDe([
        Compra(dia, 30, id: '200-0', descricao: 'Feira', gastador: 'caio-la')
      ], [caio]);
      final store = await montar(tester, RepositorioMemoria(),
          abrir: () async => texto);
      await tester.tap(find.text('Receber gastos de outro celular'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Juntar 1 gastos novos'), findsOneWidget);
      expect(find.textContaining('Gastadores novos: Caio'), findsOneWidget);
      await tester.tap(find.text('Juntar'));
      // a gravação do Store anda fora do relógio falso do teste
      await tester
          .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(store.compras.single.descricao, 'Feira');
      expect(store.gastadores.single.nome, 'Caio');
      expect(find.text('1 gastos recebidos'), findsOneWidget);
    });

    testWidgets('receber um backup avisa e não muda nada', (tester) async {
      final store = await montar(tester, RepositorioMemoria(),
          abrir: () async => '{"versao": 4, "compras": [], '
              '"catCompra": [], "catEvento": []}');
      await tester.tap(find.text('Receber gastos de outro celular'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Config → Backup'), findsOneWidget);
      expect(store.compras, isEmpty);
    });
  });
}
