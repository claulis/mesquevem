var _seq = 0;
String novoId() => '${DateTime.now().microsecondsSinceEpoch}-${_seq++}';

/// Instante (microssegundos) em que o gasto foi criado: o id começa por ele
/// ([novoId]). Id sem instante (backup antigo): 0.
int instanteDe(Compra c) => int.tryParse(c.id.split('-').first) ?? 0;

class Compra {
  // imutável: o Store compartilha compras entre o estado antigo e o novo
  final String id;
  final DateTime data;
  final double valor;

  /// [gastador] é o id de um Gastador; vazio = "Todos".
  final String descricao, categoria, evento, gastador;
  Compra(this.data, this.valor,
      {String? id,
      this.descricao = '',
      this.categoria = '',
      this.evento = '',
      this.gastador = ''})
      : id = id ?? novoId();

  Map<String, dynamic> toJson() => {
        'id': id,
        'data': data.toIso8601String(),
        'valor': valor,
        'descricao': descricao,
        'categoria': categoria,
        'evento': evento,
        'gastador': gastador,
      };

  /// Cópia com campos trocados. Campo novo entra aqui e em [toJson]; o teste
  /// "copiaCom preserva todos os campos" acusa se faltar.
  Compra copiaCom(
          {String? id, String? categoria, String? evento, String? gastador}) =>
      Compra(data, valor,
          id: id ?? this.id,
          descricao: descricao,
          categoria: categoria ?? this.categoria,
          evento: evento ?? this.evento,
          gastador: gastador ?? this.gastador);

  // campos novos: ler com default (`?? ''`) para aceitar dados antigos
  factory Compra.fromJson(Map<String, dynamic> j) {
    final valor = (j['valor'] as num).toDouble();
    // valores antigos (zero, negativo, enormes) são aceitos: recusar um só
    // tornaria todos os dados ilegíveis. Só não finito (1e400 num backup
    // editado vira Infinity) é recusado, porque o JSON não o grava.
    if (!valor.isFinite) {
      throw FormatException('valor inválido: $valor');
    }
    return Compra(
      // com "Z" (UTC, backup editado à mão) a data vira hora local: o mês
      // é comparado no fuso do aparelho. Sem "Z" já é local (nada muda).
      DateTime.parse(j['data']).toLocal(),
      valor,
      id: j['id'],
      descricao: j['descricao'] ?? '',
      // nomes de categoria são comparados sem espaços nas pontas
      categoria: (j['categoria'] as String? ?? '').trim(),
      evento: (j['evento'] as String? ?? '').trim(),
      gastador: j['gastador'] as String? ?? '',
    );
  }
}
