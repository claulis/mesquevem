import 'package:flutter/material.dart' show DateTimeRange;
import 'package:flutter_test/flutter_test.dart';
import 'package:compras/data/compra.dart';
import 'package:compras/features/compras/filtro.dart';

void main() {
  final pao = Compra(DateTime(2026, 3, 1), 10,
      descricao: 'Pão', categoria: 'Alimentação', gastador: 'a');
  final cinema = Compra(DateTime(2026, 3, 15, 20), 40,
      descricao: 'Cinema', categoria: 'Lazer', evento: 'Férias', gastador: 'b');
  final paoFerias = Compra(DateTime(2026, 3, 31, 23), 12,
      descricao: 'pão de queijo', evento: 'Férias', gastador: 'a');
  final semDono = Compra(DateTime(2026, 4, 1), 5, descricao: 'Pão doce');
  final cs = [pao, cinema, paoFerias, semDono];
  final marco = DateTimeRange(
      start: DateTime(2026, 3, 1), end: DateTime(2026, 3, 31));

  test('sem filtro devolve tudo', () {
    expect(filtrar(cs), cs);
  });

  test('um filtro por vez', () {
    expect(filtrar(cs, texto: ' PAO '), [pao, paoFerias, semDono]);
    expect(filtrar(cs, texto: 'lazer'), [cinema], reason: 'acha a categoria');
    expect(filtrar(cs, periodo: marco), [pao, cinema, paoFerias],
        reason: 'os dois dias do período entram');
    expect(filtrar(cs, evento: 'Férias'), [cinema, paoFerias]);
    expect(filtrar(cs, gastador: 'a'), [pao, paoFerias]);
    expect(filtrar(cs, gastador: ''), [semDono], reason: '"Todos"');
  });

  test('combinações de 2, 3 e 4 filtros', () {
    expect(filtrar(cs, texto: 'pão', gastador: 'a'), [pao, paoFerias]);
    expect(filtrar(cs, texto: 'pão', periodo: marco, evento: 'Férias'),
        [paoFerias]);
    expect(
        filtrar(cs,
            texto: 'pao', periodo: marco, evento: 'Férias', gastador: 'a'),
        [paoFerias]);
    expect(filtrar(cs, texto: 'cinema', gastador: 'a'), isEmpty);
  });

  group('sugestões do gasto novo', () {
    final cs = [
      Compra(DateTime(2026, 9, 1), 30, descricao: 'Supermercado'),
      Compra(DateTime(2026, 9, 5), 8, descricao: 'Café', categoria: 'Lazer'),
      Compra(DateTime(2026, 9, 6), 9, descricao: 'cafe'), // repetida
      Compra(DateTime(2026, 9, 7), 100, descricao: 'Geladeira (1/3)'),
      Compra(DateTime(2026, 8, 1), 5, descricao: ''),
    ];

    test('semParcela tira o (n/m)', () {
      expect(semParcela('Geladeira (2/12)'), 'Geladeira');
      expect(semParcela('(1/3)'), '');
      expect(semParcela('Pão'), 'Pão');
    });

    test('sugere no começo de palavra, sem acento, recentes primeiro', () {
      expect(sugestoesDescricao(cs, 'merc'), ['Supermercado']);
      expect(sugestoesDescricao(cs, 'CAF'), ['cafe']); // a mais recente
      expect(sugestoesDescricao(cs, ''),
          ['Geladeira', 'cafe', 'Supermercado']);
      expect(sugestoesDescricao(cs, 'xyz'), isEmpty);
    });

    test('ultimoCom: categoria da última vez e gastadores da divisão', () {
      final dia = DateTime(2026, 9, 9);
      final u = ultimoCom([
        Compra(DateTime(2026, 9, 1), 8,
            descricao: 'Café', categoria: 'Lazer', gastador: 'a'),
        Compra(dia, 5, descricao: 'café', categoria: 'Alimentação',
            gastador: 'a'),
        Compra(dia, 5, descricao: 'café', categoria: 'Alimentação',
            gastador: 'b'),
      ], 'Cafe');
      expect(u?.categoria, 'Alimentação');
      expect(u?.gastadores, {'a', 'b'});
      expect(ultimoCom(cs, 'nada'), isNull);
      expect(ultimoCom(cs, ''), isNull);
    });

    test('ultimoLancamento soma as partes do gasto dividido', () {
      final dia = DateTime(2026, 9, 9);
      final partes = [
        Compra(dia, 25, id: '2000000-0', descricao: 'Pizza', gastador: 'a'),
        Compra(dia, 25, id: '2000001-1', descricao: 'Pizza', gastador: 'b'),
      ];
      final u = ultimoLancamento([
        Compra(DateTime(2026, 9, 20), 99, id: '1000000-0', descricao: 'Antes'),
        ...partes,
      ]);
      expect(u?.compra.descricao, 'Pizza');
      expect(u?.total, 50);
      expect(u?.gastadores, {'a', 'b'});
      expect(ultimoLancamento([]), isNull);
    });
  });
}
