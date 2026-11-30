import 'dart:convert';
import '../features/compras/filtro.dart' show semAcento;
import 'compra.dart';
import 'gastador.dart';
import 'repositorio.dart';

/// Família com celular central: os outros celulares mandam os gastos novos
/// num "pacote" (arquivo), e o central junta sem duplicar (pelo id).

/// Instante (microssegundos) em que o gasto foi criado: o id começa por ele
/// ([novoId]). Id sem instante (backup antigo): 0.
int instanteDe(Compra c) => int.tryParse(c.id.split('-').first) ?? 0;

/// Texto do pacote: só [cs], os gastadores citados neles e as categorias e
/// eventos usados. Mesmo formato do backup, dentro de {"pacote": 1}.
String pacoteDe(List<Compra> cs, List<Gastador> todos) {
  final ids = {for (final c in cs) c.gastador};
  final d = Dados(
    compras: cs,
    catCompra: {
      for (final c in cs)
        if (c.categoria.isNotEmpty) c.categoria
    }.toList(),
    catEvento: {
      for (final c in cs)
        if (c.evento.isNotEmpty) c.evento
    }.toList(),
    gastadores: [
      for (final g in todos)
        if (ids.contains(g.id)) g
    ],
  );
  return const JsonEncoder.withIndent('  ').convert({'pacote': 1, 'dados': d});
}

/// Lê um pacote, com a mesma validação do backup. Um backup completo é
/// recusado: substituir tudo é em Config → Backup.
Dados lerPacote(String texto) {
  if (texto.startsWith('﻿')) texto = texto.substring(1);
  final j = jsonDecode(texto);
  if (j is! Map<String, dynamic>) {
    throw const FormatException('não é um arquivo do app Mês que Vem');
  }
  if (!j.containsKey('pacote')) {
    throw const FormatException('é um backup completo, não gastos de outro '
        'celular; para substituir tudo, use Config → Backup');
  }
  final dados = j['dados'];
  if (dados is! Map<String, dynamic>) {
    throw const FormatException('pacote sem dados');
  }
  return Dados.deTexto(jsonEncode(dados));
}

/// true se [texto] (JSON) é um pacote de gastos, e não um backup.
bool ehPacote(String texto) {
  try {
    final j = jsonDecode(texto.startsWith('﻿') ? texto.substring(1) : texto);
    return j is Map<String, dynamic> && j.containsKey('pacote');
  } on FormatException {
    return false;
  }
}

typedef ResultadoPacote = ({
  int novos,
  int repetidos,
  List<String> gastadoresNovos,
});

/// Junta o pacote [p] em [d] (altera [d]):
/// - gastador: casado pelo nome (sem acento/maiúscula); se não houver, entra
///   (só se algum gasto novo for dele);
/// - gasto: id que já existe fica como está (o central manda); novo entra com
///   o gastador traduzido para o id daqui;
/// - categoria/evento que não existe aqui é criado sem limite (senão o gasto
///   não aparece nos painéis da tela principal).
ResultadoPacote juntarPacote(Dados d, Dados p) {
  final mapa = <String, String>{};
  final gastadoresNovos = <String>[];
  // só traduz (e cria) o gastador quando um gasto novo precisa dele
  String traduzir(String id) {
    if (id.isEmpty) return '';
    final pronto = mapa[id];
    if (pronto != null) return pronto;
    final g = p.gastadores.where((x) => x.id == id).firstOrNull;
    if (g == null) return mapa[id] = ''; // citado mas não enviado: "Todos"
    final aqui = d.gastadores
        .where((x) => semAcento(x.nome.trim()) == semAcento(g.nome.trim()))
        .firstOrNull;
    if (aqui != null) return mapa[id] = aqui.id;
    // id de lá pode, em tese, já existir aqui (outro gastador): gera outro
    final novo = d.gastadores.any((x) => x.id == g.id)
        ? Gastador(g.nome, g.aniversario, g.sexo)
        : g;
    d.gastadores.add(novo);
    gastadoresNovos.add(novo.nome);
    return mapa[id] = novo.id;
  }

  final ids = {for (final c in d.compras) c.id};
  var novos = 0, repetidos = 0;
  for (final c in p.compras) {
    if (!ids.add(c.id)) {
      repetidos++;
      continue;
    }
    novos++;
    d.compras.add(c.copiaCom(gastador: traduzir(c.gastador)));
    if (c.categoria.isNotEmpty && !d.catCompra.contains(c.categoria)) {
      d.catCompra.add(c.categoria);
    }
    if (c.evento.isNotEmpty && !d.catEvento.contains(c.evento)) {
      d.catEvento.add(c.evento);
    }
  }
  return (
    novos: novos,
    repetidos: repetidos,
    gastadoresNovos: gastadoresNovos,
  );
}
