import 'package:flutter/material.dart' show DateTimeRange;
import '../../data/compra.dart';

const _acentos = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'é': 'e', 'ê': 'e',
  'è': 'e', 'ë': 'e', 'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ó': 'o',
  'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ú': 'u', 'ù': 'u', 'û': 'u',
  'ü': 'u', 'ç': 'c', 'ñ': 'n',
};

/// Minúsculas e sem acento: "Pão" e "pao" se acham.
String semAcento(String s) =>
    s.toLowerCase().split('').map((c) => _acentos[c] ?? c).join();

/// Gastos que passam em todos os filtros preenchidos (E). [texto] procura na
/// descrição e na categoria; [periodo] inclui os dois dias; [gastador] ''
/// são os sem gastador ("Todos"); null/vazio não filtra.
List<Compra> filtrar(List<Compra> cs,
    {String texto = '',
    DateTimeRange? periodo,
    String? evento,
    String? gastador}) {
  final t = semAcento(texto.trim());
  final ini = periodo?.start, fim = periodo?.end;
  final depois = fim == null ? null : DateTime(fim.year, fim.month, fim.day + 1);
  return [
    for (final c in cs)
      if ((t.isEmpty ||
              semAcento(c.descricao).contains(t) ||
              semAcento(c.categoria).contains(t)) &&
          (ini == null ||
              !c.data.isBefore(DateTime(ini.year, ini.month, ini.day))) &&
          (depois == null || c.data.isBefore(depois)) &&
          (evento == null || c.evento == evento) &&
          (gastador == null || c.gastador == gastador))
        c
  ];
}

// ---- sugestões do formulário de gasto novo ----

final _parcela = RegExp(r' ?\(\d+/\d+\)$');

/// Descrição sem o " (2/3)" que [gerarGastos] põe nas parcelas.
String semParcela(String d) => d.replaceFirst(_parcela, '').trim();

/// Descrições já usadas que contêm [texto] (sem acento: "merc" acha
/// "Supermercado"), da mais recente para a mais antiga, sem repetir.
/// [texto] vazio: as mais recentes.
List<String> sugestoesDescricao(List<Compra> cs, String texto, {int max = 5}) {
  final t = semAcento(texto.trim());
  final ordem = [...cs]..sort((a, b) => b.data.compareTo(a.data));
  final vistos = <String>{}, r = <String>[];
  for (final c in ordem) {
    final d = semParcela(c.descricao);
    final k = semAcento(d);
    if (d.isEmpty || !vistos.add(k)) continue;
    if (!k.contains(t)) continue;
    r.add(d);
    if (r.length == max) break;
  }
  return r;
}

/// Categoria, evento e gastadores da última vez (pela data) em que
/// [descricao] foi lançada. Gasto dividido vira um gasto por pessoa no mesmo
/// dia: junta os gastadores dele ('' = "Todos" fica de fora).
({String categoria, String evento, Set<String> gastadores})? ultimoCom(
    List<Compra> cs, String descricao) {
  final k = semAcento(semParcela(descricao));
  if (k.isEmpty) return null;
  final mesmos = cs.where((c) => semAcento(semParcela(c.descricao)) == k);
  if (mesmos.isEmpty) return null;
  final ultimo = mesmos.reduce((a, b) => b.data.isAfter(a.data) ? b : a);
  return (
    categoria: ultimo.categoria,
    evento: ultimo.evento,
    gastadores: {
      for (final c in mesmos)
        if (c.data == ultimo.data && c.gastador.isNotEmpty) c.gastador
    },
  );
}

/// O último lançamento: o gasto criado por último (o id começa pelo instante
/// da criação, [novoId]) e os criados junto com ele, porque um gasto
/// dividido vira um por pessoa. [total] soma as partes; [gastadores] são os
/// da divisão ('' = "Todos" fica de fora).
({Compra compra, double total, Set<String> gastadores})? ultimoLancamento(
    List<Compra> cs) {
  const t = instanteDe;
  if (cs.isEmpty) return null;
  final u = cs.reduce((a, b) => t(b) > t(a) ? b : a);
  // ponytail: "criados juntos" = mesmo dia, descrição e categoria, até 1 s
  // antes; um id sem instante (backup antigo) cai só no próprio gasto
  final lote = [
    for (final c in cs)
      if (c.data == u.data &&
          c.descricao == u.descricao &&
          c.categoria == u.categoria &&
          (c.id == u.id || (t(u) > 0 && t(u) - t(c) < 1000000)))
        c
  ];
  return (
    compra: u,
    total: lote.fold(0.0, (s, c) => s + c.valor),
    gastadores: {
      for (final c in lote)
        if (c.gastador.isNotEmpty) c.gastador
    },
  );
}

/// Gastos em ordem de data ([recentes]: o mais recente primeiro; no mesmo
/// dia, o lançado por último primeiro), com os de uma mesma divisão juntos:
/// um gasto dividido vira um por gastador, criados no mesmo instante.
List<List<Compra>> agrupar(List<Compra> cs, {bool recentes = true}) {
  final ord = [...cs]..sort((a, b) {
      final c = a.data.compareTo(b.data);
      final r = c != 0 ? c : instanteDe(a).compareTo(instanteDe(b));
      return recentes ? -r : r;
    });
  final grupos = <List<Compra>>[];
  for (final c in ord) {
    final g = grupos.isEmpty ? null : grupos.last;
    final p = g?.first;
    // ponytail: "mesma divisão" = mesmo dia, descrição, categoria e evento,
    // gastador diferente e criado até 1 s depois; id sem instante fica só
    if (p != null &&
        c.gastador.isNotEmpty &&
        p.data == c.data &&
        p.descricao == c.descricao &&
        p.categoria == c.categoria &&
        p.evento == c.evento &&
        instanteDe(p) > 0 &&
        instanteDe(c) > 0 &&
        (instanteDe(p) - instanteDe(c)).abs() < 1000000 &&
        g!.every((x) => x.gastador.isNotEmpty && x.gastador != c.gastador)) {
      g.add(c);
    } else {
      grupos.add([c]);
    }
  }
  return grupos;
}
