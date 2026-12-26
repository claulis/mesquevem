import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/dialogo.dart';
import '../../core/format.dart';
import '../../core/salvar.dart';
import '../../data/compra.dart';
import '../../data/divisao.dart';
import '../../data/recorrente.dart';
import '../../state/privacidade.dart';
import '../../state/store.dart';
import 'filtro.dart';

class ComprasPage extends StatefulWidget {
  const ComprasPage({super.key});

  @override
  State<ComprasPage> createState() => _ComprasPageState();

  static Widget _drop(String rotulo, List<String> opcoes, String? valor,
      ValueChanged<String?> onChanged) {
    // inclui o valor atual mesmo que a categoria já tenha sido excluída
    final itens = {...opcoes, if (valor != null) valor};
    return DropdownButton<String>(
      isExpanded: true,
      hint: Text(rotulo),
      value: valor,
      items: [
        for (final o in itens) DropdownMenuItem(value: o, child: Text(o))
      ],
      onChanged: onChanged,
    );
  }

  /// Formulário de gasto recorrente (novo, ou edição de [r]): o mesmo do
  /// gasto, com o dia do mês no lugar da data e sem parcelas.
  static Future<void> formularioRecorrente(BuildContext context,
          [Recorrente? r]) =>
      formulario(context, null, true, r);

  /// Formulário de nova compra (ou de edição, com [c]). Usado também pelo
  /// botão "+ Gasto" da tela principal e, com [recorrente], pelos gastos
  /// recorrentes ([formularioRecorrente]).
  static Future<void> formulario(BuildContext context,
      [Compra? c, bool recorrente = false, Recorrente? r]) async {
    final store = context.read<Store>();
    final desc = TextEditingController(text: c?.descricao ?? r?.descricao);
    final original = c?.valor ?? r?.valor;
    final valorInicial = original == null ? '' : fmtNumero(original);
    final valor = TextEditingController(text: valorInicial);
    var data = c?.data ?? DateTime.now();
    final diaCampo = TextEditingController(text: r == null ? '' : '${r.dia}');
    String? erroDia;
    var dia = 1;
    final categoria = c?.categoria ?? r?.categoria ?? '';
    final evento = c?.evento ?? r?.evento ?? '';
    String? cat = categoria.isEmpty ? null : categoria;
    String? ev = evento.isEmpty ? null : evento;
    // '' = Todos; gastador já excluído também volta a Todos
    var gast =
        store.gastadores.any((g) => g.id == c?.gastador) ? c!.gastador : '';
    String? erroValor, erroParcelas;
    // só em gasto novo: parcelas e divisão entre os gastadores marcados
    final parcelasCampo = TextEditingController(text: '1');
    final divididos = <String>{...?r?.gastadores};
    var parcelas = 1;
    // gasto novo do dia a dia: valor primeiro (teclado já aberto), descrição
    // que sugere e preenche o resto da última vez, e "repetir último"
    final rapido = c == null && !recorrente;
    final focoDesc = FocusNode();
    final ultimo = rapido ? ultimoLancamento(store.compras) : null;
    void preencherDe(String descricao) {
      final u = ultimoCom(store.compras, descricao);
      if (u == null) return;
      // categoria/gastador excluídos depois: não volta
      cat = store.categorias(TipoCategoria.compra).contains(u.categoria)
          ? u.categoria
          : cat;
      ev = store.categorias(TipoCategoria.evento).contains(u.evento)
          ? u.evento
          : ev;
      divididos
        ..clear()
        ..addAll(u.gastadores
            .where((id) => store.gastadores.any((g) => g.id == id)));
    }

    Widget campoDesc() => TextField(
        controller: desc,
        decoration: const InputDecoration(labelText: 'Descrição'));

    // o diálogo devolve o valor já validado, ou null se cancelado
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => DonoDosCampos(
        campos: [desc, valor, parcelasCampo, diaCampo, focoDesc],
        builder: (ctx, setD) => AlertDialog(
          title: Text(recorrente
              ? (r == null ? 'Novo gasto recorrente' : 'Editar gasto recorrente')
              : (c == null ? 'Novo gasto' : 'Editar gasto')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (ultimo != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: ActionChip(
                    avatar: const Icon(Icons.replay, size: 18),
                    tooltip: 'Repetir último',
                    label: Text([
                      if (semParcela(ultimo.compra.descricao).isNotEmpty)
                        semParcela(ultimo.compra.descricao),
                      fmtValor(ultimo.total),
                    ].join(' · ')),
                    // data continua hoje e 1 parcela: só copia o que se repete
                    onPressed: () => setD(() {
                      final u = ultimo.compra;
                      valor.text = fmtNumero(ultimo.total);
                      desc.text = semParcela(u.descricao);
                      erroValor = null;
                      cat = u.categoria.isEmpty ? null : u.categoria;
                      ev = u.evento.isEmpty ? null : u.evento;
                      divididos
                        ..clear()
                        ..addAll(ultimo.gastadores.where(
                            (id) => store.gastadores.any((g) => g.id == id)));
                    }),
                  ),
                ),
              if (!rapido) campoDesc(),
              TextField(
                  controller: valor,
                  autofocus: rapido,
                  onChanged: (_) {
                    if (erroValor != null) setD(() => erroValor = null);
                  },
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                      labelText: 'Valor (R\$)', errorText: erroValor)),
              if (rapido)
                RawAutocomplete<String>(
                  textEditingController: desc,
                  focusNode: focoDesc,
                  optionsBuilder: (v) =>
                      sugestoesDescricao(store.compras, v.text),
                  onSelected: (d) => setD(() => preencherDe(d)),
                  fieldViewBuilder: (_, ctl, foco, __) => TextField(
                      controller: ctl,
                      focusNode: foco,
                      textCapitalization: TextCapitalization.sentences,
                      decoration:
                          const InputDecoration(labelText: 'Descrição')),
                  optionsViewBuilder: (_, escolher, opcoes) => Align(
                    alignment: Alignment.topLeft,
                    child: Material(
                      elevation: 4,
                      child: ConstrainedBox(
                        constraints:
                            const BoxConstraints(maxHeight: 220, maxWidth: 280),
                        child: ListView(
                          padding: EdgeInsets.zero,
                          shrinkWrap: true,
                          children: [
                            for (final o in opcoes)
                              ListTile(
                                  dense: true,
                                  title: Text(o),
                                  onTap: () => escolher(o)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              _drop(
                  'Categoria do gasto',
                  store.categorias(TipoCategoria.compra),
                  cat,
                  (v) => setD(() => cat = v)),
              _drop('Evento', store.categorias(TipoCategoria.evento), ev,
                  (v) => setD(() => ev = v)),
              if (c == null) ...[
                if (!recorrente)
                TextField(
                    controller: parcelasCampo,
                    onChanged: (_) {
                      if (erroParcelas != null) {
                        setD(() => erroParcelas = null);
                      }
                    },
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                        labelText: 'Parcelas (1 a $maxParcelas)',
                        helperText: 'O valor é o total; vira uma parcela por mês',
                        errorText: erroParcelas)),
                if (store.gastadores.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                          'Gastadores (marque "Todos" ou mais de um para dividir)')),
                  if (store.gastadores.length > 1)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      tristate: true,
                      title: const Text('Todos'),
                      // parte marcada: traço
                      value: divididos.isEmpty
                          ? false
                          : store.gastadores
                                  .every((g) => divididos.contains(g.id))
                              ? true
                              : null,
                      onChanged: (_) => setD(() {
                        final todos = store.gastadores
                            .every((g) => divididos.contains(g.id));
                        divididos.clear();
                        if (!todos) {
                          divididos.addAll(store.gastadores.map((g) => g.id));
                        }
                      }),
                    ),
                  for (final g in store.gastadores)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(g.nome),
                      value: divididos.contains(g.id),
                      onChanged: (x) => setD(() =>
                          x == true ? divididos.add(g.id) : divididos.remove(g.id)),
                    ),
                ],
              ] else
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: gast,
                decoration: const InputDecoration(labelText: 'Gastador'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('Todos')),
                  for (final g in store.gastadores)
                    DropdownMenuItem(value: g.id, child: Text(g.nome)),
                ],
                onChanged: (v) => setD(() => gast = v ?? ''),
              ),
              const SizedBox(height: 8),
              if (recorrente)
                TextField(
                    controller: diaCampo,
                    onChanged: (_) {
                      if (erroDia != null) setD(() => erroDia = null);
                    },
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                        labelText: 'Dia do mês (1 a 31)',
                        helperText: 'Lançado todo mês nesse dia',
                        errorText: erroDia))
              else
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today),
                label: Text(fmtData(data)),
                onPressed: () async {
                  final d = await showDatePicker(
                      context: ctx,
                      initialDate: data,
                      // a data atual (ex.: de um backup) tem de caber no intervalo
                      firstDate:
                          data.isBefore(DateTime(2000)) ? data : DateTime(2000),
                      lastDate:
                          data.isAfter(DateTime(2100)) ? data : DateTime(2100));
                  if (d != null) setD(() => data = d);
                },
              ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar')),
            FilledButton(
              onPressed: () {
                try {
                  if (recorrente) {
                    final n = int.tryParse(diaCampo.text.trim());
                    if (n == null || n < 1 || n > 31) {
                      setD(() => erroDia = 'Informe de 1 a 31');
                      return;
                    }
                    dia = n;
                  } else if (c == null) {
                    final n = int.tryParse(parcelasCampo.text.trim());
                    if (n == null || n < 1 || n > maxParcelas) {
                      setD(() => erroParcelas = 'Informe de 1 a $maxParcelas');
                      return;
                    }
                    parcelas = n;
                  }
                  // valor não mexido: mantém o original, mesmo que hoje
                  // lerValor o recusasse (dados antigos, mais de 2 casas)
                  Navigator.pop(
                      ctx,
                      original != null && valor.text == valorInicial
                          ? original
                          : lerValor(valor.text));
                } on FormatException catch (e) {
                  setD(() => erroValor = e.message);
                }
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    if (v == null || !context.mounted) return;
    // lido já: o diálogo libera o campo quando termina de sair da tela
    final descricao = desc.text.trim();
    if (c == null) {
      // ids na ordem da lista de gastadores; excluído no meio do caminho = fora
      final ids = [
        for (final g in store.gastadores)
          if (divididos.contains(g.id)) g.id
      ];
      if (recorrente) {
        await avisandoFalha(
            context,
            () => store.salvarRecorrente(
                Recorrente(dia, v,
                    r?.proximo ?? Recorrente.inicio(dia, DateTime.now()),
                    id: r?.id,
                    descricao: descricao,
                    categoria: cat ?? '',
                    evento: ev ?? '',
                    gastadores: ids),
                edicao: r != null));
        return;
      }
      await avisandoFalha(
          context,
          () => store.salvarCompras(gerarGastos(
              data: data,
              total: v,
              parcelas: parcelas,
              gastadores: ids,
              descricao: descricao,
              categoria: cat ?? '',
              evento: ev ?? '')));
      return;
    }
    await avisandoFalha(
        context,
        () => store.salvarCompra(
            Compra(
              data,
              v,
              id: c.id,
              descricao: descricao,
              categoria: cat ?? '',
              evento: ev ?? '',
              gastador: gast,
            ),
            edicao: true));
  }

  /// Um grupo de [agrupar]: gasto sozinho vira [linha]; dividido vira um
  /// resumo (nome e total) que abre a parte de cada gastador.
  static Widget grupo(BuildContext context, Store store, List<Compra> g) {
    if (g.length == 1) return linha(context, store, g.first);
    final c = g.first;
    return ExpansionTile(
      key: PageStorageKey(c.id),
      title: Text(c.descricao.isNotEmpty
          ? c.descricao
          : (c.categoria.isNotEmpty ? c.categoria : 'Gasto')),
      subtitle: Text([
        fmtData(c.data),
        c.categoria,
        c.evento,
        'dividido entre ${g.length}',
      ].where((t) => t.isNotEmpty).join(' · ')),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(fmtValor(g.fold(0.0, (s, x) => s + x.valor))),
        const Icon(Icons.expand_more),
      ]),
      childrenPadding: const EdgeInsets.only(left: 16),
      children: [for (final x in g) linha(context, store, x)],
    );
  }

  /// Linha de um gasto: toque edita, lixeira exclui. Usada também na lista
  /// de gastos de uma categoria.
  static Widget linha(BuildContext context, Store store, Compra c) => ListTile(
        title: Text(c.descricao.isNotEmpty
            ? c.descricao
            : (c.categoria.isNotEmpty ? c.categoria : 'Gasto')),
        subtitle: Text([
          fmtData(c.data),
          c.categoria,
          c.evento,
          if (c.gastador.isNotEmpty) store.nomeGastador(c.gastador),
        ].where((t) => t.isNotEmpty).join(' · ')),
        onTap: () => formulario(context, c),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(fmtValor(c.valor)),
          IconButton(
            icon: const Icon(Icons.delete),
            tooltip: 'Excluir',
            // sem "Tem certeza?": exclui na hora e oferece Desfazer
            // (a Compra é imutável; salvarCompra a recria com o mesmo id)
            onPressed: () async {
              final store = context.read<Store>();
              final avisos = ScaffoldMessenger.of(context);
              if (!await avisandoFalha(
                  context, () => store.removerCompra(c.id),
                  falha: 'Não foi possível excluir')) {
                return;
              }
              avisos
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(
                  content: const Text('Gasto excluído'),
                  action: SnackBarAction(
                      label: 'Desfazer',
                      onPressed: () async {
                        try {
                          await store.salvarCompra(c);
                        } catch (_) {
                          avisos.showSnackBar(const SnackBar(
                              content: Text('Não foi possível desfazer')));
                        }
                      }),
                ));
            },
          ),
        ]),
      );

}

class _ComprasPageState extends State<ComprasPage> {
  var _pesquisando = false;
  var _recentes = true; // ordem por data: o mais recente primeiro
  final _texto = TextEditingController();
  DateTimeRange? _periodo;
  String? _evento, _gastador;

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  bool get _filtrando =>
      _texto.text.trim().isNotEmpty ||
      _periodo != null ||
      _evento != null ||
      _gastador != null;

  void _limpar() => setState(() {
        _texto.clear();
        _periodo = null;
        _evento = null;
        _gastador = null;
      });

  /// Filtros da pesquisa: nome, período, evento e gastador, combinados (E).
  Widget _filtros(Store store) {
    final eventos = store.categorias(TipoCategoria.evento);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(children: [
        TextField(
          controller: _texto,
          autofocus: true,
          decoration: const InputDecoration(
              labelText: 'Nome', prefixIcon: Icon(Icons.search)),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.date_range),
              label: Text(_periodo == null
                  ? 'Período'
                  : '${fmtData(_periodo!.start)} – ${fmtData(_periodo!.end)}'),
              onPressed: () async {
                final agora = DateTime.now();
                final p = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(agora.year + 5),
                    initialDateRange: _periodo,
                    helpText: 'Período (toque 2x num dia para um dia só)');
                if (p != null) setState(() => _periodo = p);
              },
            ),
          ),
          if (_periodo != null)
            IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Limpar período',
                onPressed: () => setState(() => _periodo = null)),
        ]),
        if (eventos.isNotEmpty)
          DropdownButton<String?>(
            isExpanded: true,
            value: eventos.contains(_evento) ? _evento : null,
            items: [
              const DropdownMenuItem(value: null, child: Text('Qualquer evento')),
              for (final e in eventos) DropdownMenuItem(value: e, child: Text(e)),
            ],
            onChanged: (v) => setState(() => _evento = v),
          ),
        if (store.gastadores.isNotEmpty)
          DropdownButton<String?>(
            isExpanded: true,
            value: _gastador == '' || store.gastadores.any((g) => g.id == _gastador)
                ? _gastador
                : null,
            items: [
              const DropdownMenuItem(
                  value: null, child: Text('Qualquer gastador')),
              const DropdownMenuItem(
                  value: '', child: Text('Todos (sem gastador)')),
              for (final g in store.gastadores)
                DropdownMenuItem(value: g.id, child: Text(g.nome)),
            ],
            onChanged: (v) => setState(() => _gastador = v),
          ),
        if (_filtrando)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
                icon: const Icon(Icons.filter_alt_off),
                label: const Text('Limpar filtros'),
                onPressed: _limpar),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<Privacidade?>(); // redesenha ao ocultar/mostrar valores
    final store = context.watch<Store>();
    final ativo = _pesquisando && _filtrando;
    final compras = ativo
        ? filtrar(store.compras,
            texto: _texto.text,
            periodo: _periodo,
            evento: _evento,
            gastador: _gastador)
        : store.compras;
    final total = compras.fold(0.0, (s, c) => s + c.valor);
    final grupos = agrupar(compras, recentes: _recentes);
    return Scaffold(
      appBar: AppBar(title: const Text('Gastos'), actions: [
        IconButton(
          icon: Icon(_recentes ? Icons.arrow_downward : Icons.arrow_upward),
          tooltip: _recentes
              ? 'Mais recentes primeiro (toque para inverter)'
              : 'Mais antigos primeiro (toque para inverter)',
          onPressed: () => setState(() => _recentes = !_recentes),
        ),
        IconButton(
          icon: Icon(_pesquisando ? Icons.search_off : Icons.search),
          tooltip: _pesquisando ? 'Fechar pesquisa' : 'Pesquisar',
          onPressed: () => setState(() => _pesquisando = !_pesquisando),
        ),
      ]),
      floatingActionButton: FloatingActionButton(
          heroTag: null, // há outro botão flutuante na aba Início
          onPressed: () => ComprasPage.formulario(context),
          child: const Icon(Icons.add)),
      body: Column(children: [
        if (_pesquisando) _filtros(store),
        if (ativo)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
                '${compras.length} ${compras.length == 1 ? 'gasto' : 'gastos'}'
                ' · ${fmtValor(total)}',
                style: Theme.of(context).textTheme.titleMedium),
          ),
        Expanded(
          child: compras.isEmpty
              ? Center(
                  child: Text(ativo
                      ? 'Nenhum gasto encontrado'
                      : 'Toque em + para adicionar'))
              // builder: só monta as linhas visíveis (lista pode ficar longa)
              : ListView.builder(
                  itemCount: grupos.length,
                  itemBuilder: (context, i) =>
                      ComprasPage.grupo(context, store, grupos[i]),
                ),
        ),
      ]),
    );
  }
}
