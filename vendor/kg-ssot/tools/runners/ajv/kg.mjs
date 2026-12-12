// Núcleo puro do leitor JS do contrato do .kg.yaml e do .kg.json (o pacote npm kg-ssot).
//
// Sem fs, sem processo e sem ajv: recebe o texto e um validador do schema MUST já compilado (pelo ajv em tempo
// de execução ou pré-compilado com ajv/dist/standalone) e devolve os códigos MUST da suíte. É a peça que pode
// ir a um bundle de React Native. O comportamento é portado de tools/kg_validate.py, o leitor de referência:
//   - parseYaml: o perfil YAML 1.2 core restrito do ADR 002 (Yaml12CoreLoader, _parse, canonical, json_key);
//   - parseJson: o mesmo modelo para .kg.json no perfil JSON do contrato (_parse_json): RFC 8259 e I-JSON, BOM só
//     no início, até 128 coleções e chave repetida recusada (parse.duplicate-key);
//   - formCodes: os erros do JSON Schema traduzidos para form.<tipo>.<escopo>.<campo> (form_codes);
//   - unsafeIntegerCodes: o inteiro fora de ±(2^53−1) no .kg.json, form.type no caminho do .nan (unsafe_integer_codes);
//   - integrity: ids únicos, pontas de aresta, órfãos e external_edges (integrity_located);
//   - codes: tudo junto, ordenado e sem repetição (code_counts/codes);
//   - warnings: os avisos SHOULD (warnings da referência): o schema SHOULD sem o que o MUST já acusa, a data sem
//     aspas, os três avisos do perfil no .kg.yaml (yaml.unsafe-integer, yaml.lone-surrogate, yaml.depth-over-128)
//     e os de coerência (coherence_located).
import { Composer, Parser, isAlias, isMap, isPair, isScalar, isSeq } from 'yaml';

// format: date é asserção (ADR 002): AAAA-MM-DD que existe no calendário, ano de 0001 a 9999, como o
// datetime.date.fromisoformat do leitor de referência. É uma regex, e não uma função, para que o validador
// pré-compilado (standalone) a carregue inline, sem import de código de formato.
export const DATE_RE = new RegExp(
  '^(?:(?!0000)[0-9]{4}-(?:(?:0[1-9]|1[0-2])-(?:0[1-9]|1[0-9]|2[0-8])|(?:0[13-9]|1[0-2])-(?:29|30)|(?:0[13578]|1[02])-31)'
  + '|(?:[0-9]{2}(?:0[48]|[2468][048]|[13579][26])|(?:0[48]|[2468][048]|[13579][26])00)-02-29)$');

// As opções do ajv que o leitor exige: todos os erros (o código é por conjunto), verbose (o `not` precisa do
// subschema) e o formato date acima. O pattern do ajv já é ECMA-262 (flag u), como o _ecma_pattern da referência.
export const AJV_OPTIONS = { allErrors: true, strict: false, verbose: true, formats: { date: DATE_RE } };

const MAX_DEPTH = 1000; // coleções abertas de uma vez (MAX_DEPTH da referência)
// coleções aninhadas que o perfil do modelo admite (PROFILE_DEPTH da referência): MUST no .kg.json. No .kg.yaml é
// só aviso (yaml.depth-over-128), medido por warnings().
const PROFILE_DEPTH = 128;
const SLUG = /^[A-Za-z_][A-Za-z0-9_-]*$/;
const EXTERNAL_REF = /^(?:\.?[A-Za-z0-9_][A-Za-z0-9_.-]*\/)*\.?[A-Za-z0-9_][A-Za-z0-9_.-]*\.kg\.(?:yaml|json)#[A-Za-z][A-Za-z0-9_]*$/;
const isExternal = (ref) => typeof ref === 'string' && EXTERNAL_REF.test(ref); // is_external da referência
const CORE_INT = /^(?:[-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+)$/;
const Y = 'tag:yaml.org,2002:';
// O timestamp do YAML 1.1 (o resolvedor implícito do PyYAML, que o Yaml12CoreLoader da referência mantém): no 1.2
// core ele é texto, mas um leitor 1.1 o leria como data, e por isso a forma sem aspas avisa (yaml.unquoted-date).
const YAML11_TIMESTAMP = new RegExp('^(?:[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'
  + '|[0-9][0-9][0-9][0-9]-[0-9][0-9]?-[0-9][0-9]?(?:[Tt]|[ \\t]+)[0-9][0-9]?:[0-9][0-9]:[0-9][0-9](?:\\.[0-9]*)?'
  + '(?:[ \\t]*(?:Z|[-+][0-9][0-9]?(?::[0-9][0-9])?))?)$');

// O !!timestamp explícito aceito pelo perfil (STRICT_TIMESTAMP da referência): a interseção do construtor do PyYAML com
// o do yaml, sem tab entre a data e a hora (decisão de contrato de 2026-10-19).
const STRICT_TIMESTAMP = /^[0-9]{4}-[0-9]{1,2}-[0-9]{1,2}(?:(?:[Tt]| +)[0-9]{1,2}:[0-9]{2}:[0-9]{2}(?:\.[0-9]+)?(?: *(?:Z|[-+][012]?[0-9](?::[0-9]{2})?))?)?$/;

class ParseError extends Error {
  constructor(code) { super(code); this.code = code; }
}

// .nan e .inf: o JSON não os representa. Um símbolo não é número, texto, objeto nem lista para o ajv, como o
// NonFinite da referência para o jsonschema; o texto é o repr do Python (nan, inf, -inf).
const NON_FINITE = new Map([[NaN, Symbol('nan')], [Infinity, Symbol('inf')], [-Infinity, Symbol('-inf')]]);
const nonFiniteOf = (x) => (Number.isNaN(x) ? NON_FINITE.get(NaN) : NON_FINITE.get(x));
const isNonFinite = (v) => typeof v === 'symbol' && [...NON_FINITE.values()].includes(v);
// !!binary vira bytes na referência: um valor opaco que não é NonFinite.
const BYTES = Symbol('bytes');

export const isObj = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);

function setOwn(obj, key, value) {
  Object.defineProperty(obj, key, { value, enumerable: true, writable: true, configurable: true });
}

// O repr curto de um float do Python (repr(1e16) == '1e+16', repr(1.0) == '1.0'): a forma da chave numérica.
function pyFloatRepr(x) {
  if (Number.isNaN(x)) return 'nan';
  if (!Number.isFinite(x)) return x > 0 ? 'inf' : '-inf';
  if (x === 0) return Object.is(x, -0) ? '-0.0' : '0.0';
  const [mant, expText] = Math.abs(x).toExponential().split('e');
  const exp = Number(expText);
  const digits = mant.replace('.', '');
  const sign = x < 0 ? '-' : '';
  if (exp < -4 || exp >= 16) {
    const m = digits.length > 1 ? `${digits[0]}.${digits.slice(1)}` : digits;
    return `${sign}${m}e${exp < 0 ? '-' : '+'}${String(Math.abs(exp)).padStart(2, '0')}`;
  }
  if (exp < 0) return `${sign}0.${'0'.repeat(-exp - 1)}${digits}`;
  const int = digits.slice(0, exp + 1).padEnd(exp + 1, '0');
  const frac = digits.slice(exp + 1);
  return `${sign}${int}.${frac || '0'}`;
}

// str() do Python sobre um valor do documento: é com ele que a referência compara ids e pontas de aresta.
export function pyStr(v) {
  if (typeof v === 'string') return v;
  if (v === null || v === undefined) return 'None';
  if (typeof v === 'boolean') return v ? 'True' : 'False';
  if (typeof v === 'number') return Number.isInteger(v) && Math.abs(v) < 1e16 ? String(v) : pyFloatRepr(v);
  if (isNonFinite(v)) return `NonFinite(${v.description})`;
  if (v === BYTES) return "b''";
  if (Array.isArray(v)) return `[${v.map(pyStr).join(', ')}]`;
  return `{${Object.entries(v).map(([k, x]) => `'${k}': ${pyStr(x)}`).join(', ')}}`;
}

// ---------------------------------------------------------------- YAML 1.2 core restrito

const KNOWN_SCALAR_TAGS = new Set([`${Y}str`, `${Y}int`, `${Y}float`, `${Y}bool`, `${Y}null`, `${Y}binary`, `${Y}timestamp`]);
const KNOWN_COLLECTION_TAGS = new Set([`${Y}map`, `${Y}seq`]);

// O escalar como a referência o constrói: (valor, chave na forma JSON).
function scalarOf(node) {
  const { tag, value } = node;
  if (tag && !KNOWN_SCALAR_TAGS.has(tag)) throw new ParseError('parse.yaml-error'); // sem construtor no perfil
  if (tag === `${Y}int`) {
    const src = String(node.source ?? value);
    if (!CORE_INT.test(src)) throw new ParseError('parse.yaml-error'); // !!int 0b11: o 1.2 core não lê
    const big = src.startsWith('0o') ? BigInt(src) : BigInt(src.replace(/^\+/, ''));
    return { value: Number(big), key: big.toString(), int: true };
  }
  if (tag === `${Y}timestamp`) {
    const src = String(node.source ?? value);
    if (!STRICT_TIMESTAMP.test(src)) throw new ParseError('parse.yaml-error'); // !!timestamp sem data na forma estrita
    return { value: src, key: src };
  }
  if (tag === `${Y}binary`) return { value: BYTES, key: "b''" };
  if (value === null || value === undefined) return { value: null, key: 'null' };
  if (typeof value === 'boolean') return { value, key: String(value) };
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) {
      return { value: nonFiniteOf(value), key: Number.isNaN(value) ? 'NaN' : value > 0 ? 'Infinity' : '-Infinity' };
    }
    const src = node.type === 'PLAIN' ? String(node.source) : '';
    if (tag !== `${Y}float` && CORE_INT.test(src)) {
      const big = src.startsWith('0o') || src.startsWith('0x') ? BigInt(src) : BigInt(src.replace(/^\+/, ''));
      return { value, key: big.toString(), int: true };
    }
    return { value, key: pyFloatRepr(value) };
  }
  if (typeof value === 'string') return { value, key: value };
  throw new ParseError('parse.yaml-error');
}

// A profundidade de coleções abertas na árvore do YAML, sem recursão e sem seguir alias (o _too_deep da
// referência conta o stream de eventos, em que o alias não abre coleção).
function tooDeep(root) {
  const stack = [[root, 0]];
  while (stack.length) {
    const [node, d] = stack.pop();
    if (isMap(node) || isSeq(node)) {
      if (d + 1 > MAX_DEPTH) return true;
      for (const item of node.items) {
        if (isPair(item)) stack.push([item.key, d + 1], [item.value, d + 1]);
        else stack.push([item, d + 1]);
      }
    } else if (isPair(node)) {
      stack.push([node.key, d], [node.value, d]);
    }
  }
  return false;
}

// Converte a árvore de um documento no valor que a referência constrói. Alias compartilha o valor (como o
// PyYAML), âncora repetida e alias sem âncora são erro de composição, chave composta é erro, e chave repetida
// é comparada na forma JSON (1 e "1" colidem; 1 e 1.0, não).
// A quebra escapada seguida de linha vazia num texto entre aspas duplas (v4.10): pela especificação do YAML, cada linha
// vazia depois da quebra escapada vira um \n, e a referência dá "x\ny"; o yaml 2.x dobra como espaço. O valor é relido
// de um texto equivalente, com as linhas vazias trocadas pelo escape \n antes da quebra escapada, que o yaml lê certo.
const ESCAPED_BREAK_THEN_EMPTY = /(?<!\\)((?:\\\\)*)\\\n((?:[ \t]*\n)+)/g;

function fixEscapedBreak(node, src) {
  if (src === null || node.type !== 'QUOTE_DOUBLE' || !Array.isArray(node.range)) return;
  const raw = src.slice(node.range[0], node.range[1]);
  if (!raw.includes('\\\n')) return;
  const fixed = raw.replace(ESCAPED_BREAK_THEN_EMPTY, (_, bs, empty) => `${bs}${'\\n'.repeat(empty.split('\n').length - 1)}\\\n`);
  if (fixed === raw) return;
  const [d] = Array.from(new Composer({ version: '1.2', schema: 'core' }).compose(new Parser().parse(`k: ${fixed.replace(/\n/g, '\n ')}\n`)));
  const v = d && !d.errors.length && isMap(d.contents) ? d.contents.items[0].value : null;
  if (!isScalar(v) || typeof v.value !== 'string') throw new ParseError('parse.yaml-error'); // nunca o valor velho em silêncio
  node.value = v.value;
}

function convertDocument(doc, marks = {}, src = null) {
  const anchors = new Map();
  const built = new Map();
  // a data sem aspas, em chave ou valor: escalar plain na forma do timestamp 1.1, ou com a tag !!timestamp
  const noteDate = (node) => {
    if (node.tag === `${Y}timestamp`
        || (!node.tag && node.type === 'PLAIN' && typeof node.value === 'string' && YAML11_TIMESTAMP.test(node.value))) {
      marks.unquotedDate = true;
    }
  };
  const walk = (node) => {
    if (node === null || node === undefined) return null;
    if (isAlias(node)) {
      if (!anchors.has(node.source)) throw new ParseError('parse.yaml-error');
      const target = anchors.get(node.source);
      return built.has(target) ? built.get(target) : walk(target);
    }
    if (node.anchor) {
      if (anchors.has(node.anchor)) throw new ParseError('parse.yaml-error'); // found duplicate anchor
      anchors.set(node.anchor, node);
    }
    if (isScalar(node)) {
      fixEscapedBreak(node, src);
      noteDate(node);
      const v = scalarOf(node).value;
      built.set(node, v);
      return v;
    }
    if (node.tag && !KNOWN_COLLECTION_TAGS.has(node.tag)) throw new ParseError('parse.yaml-error');
    if (isSeq(node)) {
      const out = [];
      built.set(node, out);
      for (const item of node.items) out.push(walk(item));
      return out;
    }
    if (isMap(node)) {
      const out = {};
      built.set(node, out);
      const seen = new Set();
      for (const pair of node.items) {
        let keyNode = pair.key;
        if (isAlias(keyNode)) {
          if (!anchors.has(keyNode.source)) throw new ParseError('parse.yaml-error');
          keyNode = anchors.get(keyNode.source);
        } else if (keyNode && keyNode.anchor) {
          if (anchors.has(keyNode.anchor)) throw new ParseError('parse.yaml-error');
          anchors.set(keyNode.anchor, keyNode);
        }
        let key = 'null';
        if (keyNode !== null && keyNode !== undefined) {
          if (!isScalar(keyNode)) throw new ParseError('parse.yaml-error'); // chave composta (mapa ou lista)
          fixEscapedBreak(keyNode, src);
          noteDate(keyNode);
          key = scalarOf(keyNode).key;
        }
        if (seen.has(key)) throw new ParseError('parse.duplicate-key');
        seen.add(key);
        setOwn(out, key, walk(pair.value));
      }
      return out;
    }
    throw new ParseError('parse.yaml-error');
  };
  return walk(doc.contents);
}

// O documento construído, contando cada alias pelo que ele repete, passa de `budget` valores? (_expands_beyond)
function expandsBeyond(value, budget) {
  let seen = 0;
  const stack = [value];
  while (stack.length) {
    const v = stack.pop();
    seen += 1;
    if (seen > budget) return true;
    if (Array.isArray(v)) stack.push(...v);
    else if (isObj(v)) {
      const vals = Object.values(v);
      stack.push(...vals);
      seen += vals.length;
    }
  }
  return false;
}

const codePoints = (text) => {
  let n = 0;
  for (const _ of text) n += 1; // eslint-disable-line no-unused-vars
  return n;
};

// O que o perfil recusa já na leitura dos tokens, como o parser puro do PyYAML da referência
// (decisão de contrato de 2026-10-19, «o mais estrito nos três»): o tab fora de aspas, de bloco e de comentário (no
// espaço entre tokens ou dentro de um escalar plain) e a tag ! sem nome, também na forma !<!>. Sem recursão.
function strictTokenError(tokens) {
  const stack = [...tokens];
  while (stack.length) {
    const t = stack.pop();
    if (Array.isArray(t)) { for (const x of t) stack.push(x); continue; } // sem spread: lista enorme estoura a pilha
    if (t === null || typeof t !== 'object') continue;
    if (typeof t.source === 'string') {
      if ((t.type === 'space' || t.type === 'scalar' || t.type === 'directive') && t.source.includes('\t')) return true;
      if (t.type === 'tag' && (t.source === '!' || t.source === '!<!>')) return true;
      if ((t.type === 'single-quoted-scalar' || t.type === 'double-quoted-scalar')
          && t.source.split(/\r\n|\r|\n/).slice(1).some((line) => /^[ \t]*/.exec(line)[0].includes('\t'))) return true;
      // o texto entre aspas que não fecha no próprio token: o yaml corta o escalar na quebra e lê o resto como outra
      // coisa (aspa '' ou \" no fim da linha); o perfil recusa, como a referência
      if (t.type === 'single-quoted-scalar' && !/^'(?:[^']|'')*'$/.test(t.source)) return true;
      if (t.type === 'double-quoted-scalar' && !/^"(?:[^"\\]|\\[\s\S])*"$/.test(t.source)) return true;
    }
    for (const v of Object.values(t)) if (v !== null && typeof v === 'object') stack.push(v);
  }
  return false;
}

/** O parse do .kg.yaml no perfil do contrato: { doc, unquotedDate } ou { code: 'parse.*' }. */
export function parseYaml(text) {
  let docs;
  // O \r\n e o \r sozinho viram \n antes do parse, como na especificação do YAML e no leitor de referência (decisão
  // de contrato de 2026-10-20): sem isso, o \r ficava como caractere dentro das aspas, e o CRLF entre aspas reprovava.
  let src = text.includes('\r') ? text.replace(/\r\n?/g, '\n') : text;
  // O BOM no começo do stream é permitido pelo YAML e não conta como coluna (v4.10): o yaml 2.x o contava, e o documento
  // indentado depois dele reprovava com BAD_INDENT; a referência aceita.
  if (src.charCodeAt(0) === 0xfeff && src.charCodeAt(1) !== 0xfeff) src = src.slice(1);
  try {
    const tokens = Array.from(new Parser().parse(src));
    if (strictTokenError(tokens)) return { code: 'parse.yaml-error' };
    docs = Array.from(new Composer({
      version: '1.2', schema: 'core', uniqueKeys: false, merge: false, maxAliasCount: -1,
    }).compose(tokens));
  } catch {
    return { code: 'parse.yaml-error' }; // aninhamento que estoura a pilha do parser, entre outros
  }
  const raw = [];
  const marks = {};
  try {
    for (const d of docs) {
      if (d.errors.length) return { code: 'parse.yaml-error' };
      if (d.contents && tooDeep(d.contents)) return { code: 'parse.yaml-error' };
      raw.push(convertDocument(d, marks, src));
    }
  } catch (exc) {
    if (exc instanceof ParseError) return { code: exc.code };
    return { code: 'parse.yaml-error' };
  }
  if (expandsBeyond(raw, 2 * codePoints(text) + 1000)) return { code: 'parse.yaml-error' };
  const present = raw.filter((d) => d !== null);
  if (!present.length) return { code: 'parse.empty-document' };
  if (raw.length !== 1) return { code: 'parse.not-single-document' };
  if (!isObj(raw[0])) return { code: 'parse.root-not-mapping' };
  return { doc: raw[0], unquotedDate: Boolean(marks.unquotedDate) };
}

// ---------------------------------------------------------------- JSON

const JSON_WS = new Set([' ', '\t', '\n', '\r']);
// Só o espaço em branco da RFC 8259: o trim() do JS tiraria também NBSP, U+2028 e o BOM.
const isJsonBlank = (text) => [...text].every((c) => JSON_WS.has(c));

// Chave repetida num objeto JSON, comparada depois de desfazer o escape ("a" e "\u0061" colidem). Roda sobre um
// texto que o JSON.parse já aceitou, então a varredura só precisa achar strings, chaves e ':'.
function hasDuplicateKey(text) {
  const stack = []; // Set de chaves por objeto aberto; null por lista
  let i = 0;
  while (i < text.length) {
    const c = text[i];
    if (c === '{') { stack.push(new Set()); i += 1; } else if (c === '[') { stack.push(null); i += 1; } else if (c === '}' || c === ']') { stack.pop(); i += 1; } else if (c === '"') {
      let j = i + 1;
      while (text[j] !== '"') j += text[j] === '\\' ? 2 : 1;
      const literal = text.slice(i, j + 1);
      i = j + 1;
      const keys = stack[stack.length - 1];
      if (keys) {
        let k = i;
        while (JSON_WS.has(text[k])) k += 1;
        if (text[k] === ':') {
          const key = JSON.parse(literal);
          if (keys.has(key)) return true;
          keys.add(key);
        }
      }
    } else i += 1;
  }
  return false;
}

/** Quantas coleções (objetos e listas) o valor aninha, a raiz contando 1; para assim que passa de limit. Sem recursão
 * (collection_depth da referência). */
export function collectionDepth(value, limit = PROFILE_DEPTH) {
  let best = 0;
  const stack = [[value, 1]];
  while (stack.length) {
    const [v, d] = stack.pop();
    let items;
    if (Array.isArray(v)) items = v;
    else if (isObj(v)) items = Object.values(v);
    else continue;
    if (d > best) best = d;
    if (best > limit) return best;
    for (const x of items) stack.push([x, d + 1]);
  }
  return best;
}

// Um surrogate (U+D800 a U+DFFF) sem o par: o par alto+baixo é um caractere, como na referência.
function loneSurrogateIn(s) {
  for (let i = 0; i < s.length; i += 1) {
    const c = s.charCodeAt(i);
    if (c >= 0xd800 && c <= 0xdbff) {
      const d = s.charCodeAt(i + 1);
      if (d >= 0xdc00 && d <= 0xdfff) { i += 1; continue; }
      return true;
    }
    if (c >= 0xdc00 && c <= 0xdfff) return true;
  }
  return false;
}

/** Alguma chave ou texto do valor tem surrogate solto (has_lone_surrogate da referência)? Sem recursão. */
export function hasLoneSurrogate(value) {
  const stack = [value];
  while (stack.length) {
    const v = stack.pop();
    if (typeof v === 'string') {
      if (loneSurrogateIn(v)) return true;
    } else if (Array.isArray(v)) stack.push(...v);
    else if (isObj(v)) for (const [k, x] of Object.entries(v)) stack.push(k, x);
  }
  return false;
}

// O 1e400 do JSON.parse vira Infinity: marca como não finito, como o .inf do YAML (form.type, não form.range). Sem
// recursão (um reviver do JSON.parse desceria recursivo) e só depois da guarda de profundidade.
function markNonFinite(root) {
  const stack = [root];
  while (stack.length) {
    const v = stack.pop();
    const entries = Array.isArray(v) ? v.entries() : isObj(v) ? Object.entries(v) : null;
    if (!entries) continue;
    for (const [k, x] of entries) {
      if (typeof x === 'number' && !Number.isFinite(x)) v[k] = nonFiniteOf(x);
      else stack.push(x);
    }
  }
  return root;
}

/** O parse do .kg.json no perfil JSON do contrato: { doc } ou { code: 'parse.*' }, com o mesmo vocabulário do YAML
 * e a mesma ordem da referência (_parse_json): vazio, sintaxe, profundidade e surrogate, chave repetida, null, raiz. */
export function parseJson(text) {
  const body = text.charCodeAt(0) === 0xfeff ? text.slice(1) : text; // um BOM inicial; o segundo o JSON.parse recusa
  if (isJsonBlank(body)) return { code: 'parse.empty-document' };
  let value;
  try {
    value = JSON.parse(body);
  } catch {
    return { code: 'parse.yaml-error' }; // o vocabulário de códigos do contrato não tem parse.json-error
  }
  if (collectionDepth(value) > PROFILE_DEPTH || hasLoneSurrogate(value)) return { code: 'parse.yaml-error' };
  if (hasDuplicateKey(body)) return { code: 'parse.duplicate-key' };
  if (value === null) return { code: 'parse.empty-document' };
  if (!isObj(value)) return { code: 'parse.root-not-mapping' };
  return { doc: markNonFinite(value) };
}

// ---------------------------------------------------------------- forma (JSON Schema -> códigos)

const FORM_TYPE = {
  required: 'required', enum: 'enum', type: 'type', pattern: 'pattern', minimum: 'range', maximum: 'range',
  minLength: 'range', maxLength: 'range', const: 'const', additionalProperties: 'unknown-key', format: 'pattern',
  minItems: 'range',
};
// Erros do ajv que só embrulham outros (o jsonschema não os emite): o if/then/else, o propertyNames, os compostos.
const WRAPPERS = new Set(['if', 'propertyNames', 'allOf', 'anyOf', 'oneOf']);

// O caminho do erro, de JSON Pointer para lista com índice numérico onde o valor é lista (absolute_path).
function pathOf(pointer, doc) {
  if (!pointer) return [];
  const out = [];
  let cur = doc;
  for (const raw of pointer.slice(1).split('/')) {
    const part = raw.replace(/~1/g, '/').replace(/~0/g, '~');
    if (Array.isArray(cur)) {
      out.push(Number(part));
      cur = cur[Number(part)];
    } else {
      out.push(part);
      cur = isObj(cur) && Object.hasOwn(cur, part) ? cur[part] : undefined;
    }
  }
  return out;
}

const scopeOf = (path) => ({ meta: 'meta', nodes: 'node', edges: 'edge' })[path[0]] || 'top';
const notIndex = (p) => typeof p !== 'number';

function innerNames(path) {
  let rest = path;
  if (path[0] === 'meta') rest = path.slice(1);
  else if ((path[0] === 'nodes' || path[0] === 'edges') && path.length >= 2 && typeof path[1] === 'number') rest = path.slice(2);
  return rest.filter(notIndex);
}

/** Um erro do ajv -> códigos da suíte: form.<tipo>.<escopo>.<campo> (form_codes da referência). */
export function formCodes(err, doc) {
  if (WRAPPERS.has(err.keyword)) return [];
  const path = pathOf(err.instancePath, doc);
  let scope = path.length ? scopeOf(path) : 'top';
  const prefix = scope !== 'top' ? innerNames(path) : path.filter(notIndex);
  if (err.propertyName !== undefined) { // dentro de propertyNames: o nome da chave
    // só o nome que não é slug é form.pattern (<<, 1.0, chave com espaço). O ajv achata os ramos do anyOf (enum OU
    // ^x_): o pattern ^x_ que falha num nome slug é a mesma chave desconhecida, como no form_codes da referência
    if (!SLUG.test(err.propertyName)) return err.keyword === 'pattern' ? [`form.pattern.${scope}.${[...prefix, 'key'].join('.')}`] : [];
    return [`form.unknown-key.${scope}.${[...prefix, err.propertyName].join('.')}`];
  }
  let kind = FORM_TYPE[err.keyword] || err.keyword;
  if (err.keyword === 'not' && isObj(err.schema) && 'pattern' in err.schema) kind = 'pattern';
  if (err.keyword === 'not' && isObj(err.schema) && 'required' in err.schema) kind = 'exclusive'; // v4.12: ref e text
  // v4.20: a chave fora do lugar (x_classification no nó; desde o v4.23, também x_dispose_by, x_dispose_basis e
  // x_hold; desde o v4.24, x_downgrade; desde o v4.25, x_ritual fora de rule e policy; desde o v4.26,
  // x_processing_purpose), por not com o schema vazio,
  // que nada satisfaz
  if (err.keyword === 'not' && isObj(err.schema) && Object.keys(err.schema).length === 0) kind = 'misplaced';
  // v4.21: a forma aceita e em retirada (o apelido em português do method), por not com deprecated: true
  if (err.keyword === 'not' && isObj(err.schema) && err.schema.deprecated === true) kind = 'deprecated';
  if (err.keyword === 'required') return [`form.${kind}.${scope}.${[...prefix, err.params.missingProperty].join('.')}`];
  if (err.keyword === 'additionalProperties') {
    return [`form.${kind}.${scope}.${[...prefix, err.params.additionalProperty].join('.')}`];
  }
  scope = path.length >= 2 ? scopeOf(path) : 'top';
  if (path.length && typeof path[path.length - 1] === 'number') {
    // num item de lista dentro do nó (x_term.labels, v4.11), o caminho até a lista entra no código
    const lead = scope === 'top' ? path.slice(0, -1).filter(notIndex) : path.length > 2 ? innerNames(path.slice(0, -1)) : [];
    return [`form.${kind}.${scope}.${[...lead, 'item'].join('.')}`];
  }
  const names = scope !== 'top' ? innerNames(path) : path.filter(notIndex);
  return [`form.${kind}.${scope}.${names.length ? names.join('.') : 'root'}`];
}

// Algum valor sob v (ele incluído) satisfaz hit? Sem recursão (_contains da referência).
function contains(v, hit) {
  const stack = [v];
  while (stack.length) {
    const x = stack.pop();
    if (hit(x)) return true;
    if (Array.isArray(x)) stack.push(...x);
    else if (isObj(x)) stack.push(...Object.values(x));
  }
  return false;
}

/** Número de valor inteiro fora de ±(2^53−1) (is_unsafe_integer da referência). */
export const isUnsafeInteger = (x) => typeof x === 'number' && Number.isInteger(x) && !Number.isSafeInteger(x);

const NESTED = { node: ['provenance'] };

// form.type.<escopo>.<campo> onde algum valor satisfaz hit (_scoped_type_codes da referência).
function scopedTypeCodes(doc, hit) {
  const has = (v) => contains(v, hit);
  const out = new Set();
  for (const [key, value] of Object.entries(doc)) {
    if ((key === 'nodes' || key === 'edges') && Array.isArray(value)) {
      const scope = key === 'nodes' ? 'node' : 'edge';
      for (const item of value) {
        if (hit(item)) out.add(`form.type.${scope}.item`);
        else if (isObj(item)) {
          for (const [k, v] of Object.entries(item)) {
            if ((NESTED[scope] || []).includes(k) && isObj(v)) {
              for (const [kk, vv] of Object.entries(v)) if (has(vv)) out.add(`form.type.${scope}.${k}.${kk}`);
            } else if (has(v)) out.add(`form.type.${scope}.${k}`);
          }
        }
      }
    } else if (key === 'meta' && isObj(value)) {
      for (const [k, v] of Object.entries(value)) if (has(v)) out.add(`form.type.meta.${k}`);
    } else if (has(value)) out.add(`form.type.top.${key}`);
  }
  return out;
}

/** form.type para .nan/.inf em qualquer posição (non_finite_codes). */
export function nonFiniteCodes(doc) {
  return scopedTypeCodes(doc, isNonFinite);
}

/** form.type para o inteiro fora de ±(2^53−1), MUST no .kg.json (unsafe_integer_codes). */
export function unsafeIntegerCodes(doc) {
  return scopedTypeCodes(doc, isUnsafeInteger);
}

// ---------------------------------------------------------------- integridade

const located = (doc, key) => (Array.isArray(doc[key]) ? doc[key].filter(isObj) : []);
const has = (o, k) => Object.hasOwn(o, k);
const get = (o, k) => (has(o, k) ? o[k] : null); // dict.get: ausente e null valem None
const present = (v) => v !== null && v !== undefined;

/** Os códigos de integridade (integrity_located): corpus é Map caminho -> Set de ids, ou null. */
export function integrity(doc, corpus = null, refs = ['trigger', 'on']) {
  const out = [];
  const nodes = located(doc, 'nodes');
  const ids = new Map();
  for (const n of nodes) {
    const id = get(n, 'id');
    if (!present(id)) continue;
    const s = pyStr(id);
    ids.set(s, (ids.get(s) || 0) + 1);
    if (ids.get(s) > 1) out.push('integrity.duplicate-id');
  }
  const touched = new Set();
  for (const e of located(doc, 'edges')) {
    for (const end of ['from', 'to']) {
      const ref = get(e, end);
      if (!present(ref) || !ids.has(pyStr(ref))) out.push(`integrity.dangling-${end}`);
      else touched.add(pyStr(ref));
    }
    for (const key of refs) {
      if (!has(e, key)) continue;
      const ref = e[key];
      if (!present(ref) || !ids.has(pyStr(ref))) out.push(`integrity.dangling-${key}`);
      else touched.add(pyStr(ref));
    }
  }
  for (const e of located(doc, 'external_edges')) {
    for (const end of ['from', 'to']) {
      const ref = get(e, end);
      if (!present(ref)) continue; // from ausente: o grafo inteiro
      if (typeof ref === 'string' && ref.includes('#')) {
        const cut = ref.lastIndexOf('#');
        const path = ref.slice(0, cut);
        const nid = ref.slice(cut + 1);
        if (corpus && EXTERNAL_REF.test(ref) && !(corpus.get(path) || new Set()).has(nid)) {
          out.push('integrity.dangling-external');
        }
      } else if (ids.has(pyStr(ref))) touched.add(pyStr(ref));
      else out.push('integrity.dangling-external-local');
    }
  }
  for (const id of ids.keys()) if (!touched.has(id)) out.push('integrity.orphan-node');
  for (const n of nodes) if (!present(get(n, 'id'))) out.push('integrity.orphan-node');
  return out;
}

// ---------------------------------------------------------------- juntando

/** Os códigos MUST de um documento já parseado: lista ordenada, sem repetição. format 'json': o inteiro inseguro
 * também reprova (no YAML ele só avisaria, e este leitor não mede aviso). */
export function docCodes(doc, validate, corpus = null, format = 'yaml') {
  return docCodesWithForm(doc, validate, corpus, format).codes;
}

// A ocorrência de um código: o código e o caminho do erro. O aviso se deduplica contra o MUST por ocorrência, não por
// documento: o que o MUST acusa em OUTRO nó segue avisando (v4.21; o `must` do warning_counts da referência).
const occurrenceKey = (err, code) => `${err.instancePath}\u0000${code}`;

// docCodes e, à parte, as ocorrências form.* que o próprio validador MUST acusou (sem as do .nan nem as do inteiro
// inseguro).
function docCodesWithForm(doc, validate, corpus, format) {
  const out = new Set();
  const mustForm = new Set();
  if (!validate(doc)) {
    for (const err of validate.errors || []) {
      for (const c of formCodes(err, doc)) {
        out.add(c);
        mustForm.add(occurrenceKey(err, c));
      }
    }
  }
  for (const c of nonFiniteCodes(doc)) out.add(c);
  if (format === 'json') for (const c of unsafeIntegerCodes(doc)) out.add(c);
  for (const c of integrity(doc, corpus)) out.add(c);
  if (located(doc, 'edges').some((e) => has(e, 'on'))) out.add('yaml.forbidden-key-on');
  return { codes: [...out].sort(), mustForm };
}

/** O parse do formato pedido: 'yaml' (o default) ou 'json'. */
export function parse(text, format = 'yaml') {
  return format === 'json' ? parseJson(text) : parseYaml(text);
}

/** Os códigos MUST de um texto (codes() da referência). */
export function codes(text, validate, { format = 'yaml', corpus = null } = {}) {
  const { doc, code } = parse(text, format);
  return code ? [code] : docCodes(doc, validate, corpus, format);
}

/** O corpus de [(caminho, texto)]: Map caminho -> Set de ids (index_texts). Texto que não parseia entra vazio. */
export function indexTexts(items) {
  const index = new Map();
  for (const [name, text] of items) {
    const { doc } = parse(text, name.endsWith('.json') ? 'json' : 'yaml'); // o .kg.json pelo perfil JSON (v4.7)
    const nodes = doc && Array.isArray(doc.nodes) ? doc.nodes : [];
    index.set(name, new Set(nodes.filter((n) => isObj(n) && present(get(n, 'id'))).map((n) => pyStr(n.id))));
  }
  return index;
}

// ---------------------------------------------------------------- avisos (SHOULD)

const ISO_PREFIX = /^[0-9]{4}(-[0-9]{2}(-[0-9]{2})?)?$/;
const TESTIMONY_METHOD = /^(?:testimony|testemunho): /;  // a canônica e o alias (v4.16)
// Só espaço no sentido do str.isspace do Python (o strip da referência): o trim() do JS tira o U+FEFF, que o Python
// não tira, e não tira \x1c a \x1f nem o \x85, que o Python tira
const PY_BLANK = /^[\t-\r\x1c-\x20\x85\xa0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000]*$/;
// v4.29, o trace_is_anchor da referência: a classe de espaço do \s e do strip() do Python, explícita
const PY_WS = '\\t-\\r\\x1c-\\x20\\x85\\xa0\\u1680\\u2000-\\u200a\\u2028\\u2029\\u202f\\u205f\\u3000';
const TRACE_SHELL_MARK = /[|`]|\$\(/;
const TRACE_SHELL_WORD = new RegExp(`(?:^|[${PY_WS}])(?:grep|rg|bash|python3?|curl|jq|sed|awk|WebFetch|WebSearch)[${PY_WS}]`, 'u');
const TRACE_SEPARATOR = new RegExp(`[${PY_WS}]*\\u00b7[${PY_WS}]*|[${PY_WS}]+`, 'u');
const TRACE_SUBLIST = /[,;]/;
// o str.isalnum do Python: letra (L*) ou número (N*) de qualquer escrita, mais a pontuação de caminho
const TRACE_PATH_CHARS = /^[\p{L}\p{N}_./@+-]+$/u;
const TRACE_URL = /^[A-Za-z][A-Za-z0-9+.-]*:\/\//;
const PY_SPACE_CHAR = new RegExp(`^[${PY_WS}]$`, 'u');
const pyStrip = (s, chars = null) => {
  const inSet = chars === null ? (c) => PY_SPACE_CHAR.test(c) : (c) => chars.includes(c);
  const a = [...s];
  let i = 0;
  let j = a.length;
  while (i < j && inSet(a[i])) i += 1;
  while (j > i && inSet(a[j - 1])) j -= 1;
  return a.slice(i, j).join('');
};
function traceUnwrap(piece) {
  let p = pyStrip(pyStrip(pyStrip(piece), '"\'<>'));
  if (p.slice(0, 10).toLowerCase() === 'kg-node://') p = p.slice(10).replace(/^\/+/, '');
  return p;
}
// só a URL http(s) fica isenta da marca de comando (o caminho absoluto e o private-cite: não), sem a flag i
const TRACE_HTTP = /^[Hh][Tt][Tt][Pp][Ss]?:\/\//;
function traceIsUrl(piece) {
  return TRACE_HTTP.test(traceUnwrap(piece));
}
function tracePathOk(p) {
  if (!p) return false;
  if (p.startsWith('private-cite:') || p.startsWith('/') || TRACE_URL.test(p)) return true;
  const path = pyStrip(pyStrip(pyStrip(p.split(/[#:?]/, 1)[0]), '"\'<>'));
  if (!path || !TRACE_PATH_CHARS.test(path)) return false;
  return path.includes('/') || path.includes('.');
}
function tracePieceIsAnchor(piece) {
  if (tracePathOk(traceUnwrap(piece))) return true;
  const subs = piece.split(TRACE_SUBLIST).filter((s) => !PY_BLANK.test(s));
  if (subs.length > 1) return subs.every((s) => tracePathOk(traceUnwrap(s)));
  return subs.length === 1 && /[,;]$/.test(pyStrip(piece)) && tracePathOk(traceUnwrap(subs[0]));
}
/** O trace é âncora (v4.29), como o trace_is_anchor da referência: caminho (a parte antes de #, : ou ?, então
 * caminho:257,330 entra inteiro), URL, nó (kg-node://) ou lista deles; não é âncora o trace com comando (a marca fora
 * dos pedaços que são URL) nem com prosa. Só o próprio trace é lido. */
export function traceIsAnchor(trace) {
  const text = pyStrip(trace);
  const pieces = text.split(TRACE_SEPARATOR).filter((x) => x && !/^[,;]+$/.test(x));
  if (TRACE_SHELL_WORD.test(` ${text} `)) return false;
  if (pieces.some((x) => !traceIsUrl(x) && TRACE_SHELL_MARK.test(x.split('#', 1)[0]))) return false;
  return pieces.length > 0 && pieces.every(tracePieceIsAnchor);
}

/** Algum VALOR sob value (ele incluído; as chaves não) satisfaz hit? Sem recursão (_contains da referência). */
function containsValue(value, hit) {
  const stack = [value];
  while (stack.length) {
    const v = stack.pop();
    if (hit(v)) return true;
    if (Array.isArray(v)) stack.push(...v);
    else if (isObj(v)) stack.push(...Object.values(v));
  }
  return false;
}

/** Os avisos de coerência, que cruzam campos ou arestas (coherence_located da referência), um por ocorrência:
 * integrity.testimony-in-prod, integrity.verified-before-fact, integrity.untraced-decision e
 * integrity.refutes-unreconciled; desde o v4.12, os do critério pré-registrado (criterionCodes); desde o v4.14, a
 * notation repetida no mesmo esquema (termCodes); desde o v4.27, o field repetido no scope.when (termConditionCodes);
 * desde o v4.28, a data do fato (validFromCodes);
 * desde o v4.19, integrity.bare-decision e integrity.superseded-without-successor, com a aresta declarada neste grafo
 * (local ou external_edges com from externo); desde o v4.29, integrity.answered-question-open (question pendente que
 * um nó deste grafo já respondeu: SUPERSEDES de um nó assentado, a forma do radar, ou SUPPORTS ou TRACES_TO de uma
 * decision done, só na lista edges) e integrity.trace-not-a-path (traceIsAnchor); desde o v4.30,
 * integrity.inverted-supports (SUPPORTS da lista edges de uma afirmação, INVERTED_SUPPORTS_FROM, para uma evidence deste
 * grafo, uma vez por aresta; a aresta entre grafos não é julgada); desde o v4.31, os do nó de medição
 * (measurementCodes); desde o v4.32, o tema do ledger de decisões sem SUPERSEDES (decisionThemeCodes); desde o
 * v4.33, os do perfil de verificação (verificationCodes). */
// v4.30, o candidato 7 da decisão da v5: os tipos de afirmação que não apoiam uma evidence (o INVERTED_SUPPORTS_FROM)
const INVERTED_SUPPORTS_FROM = ['claim', 'decision', 'rule', 'policy'];
export function coherenceCodes(doc, corpus = null) {
  const out = [];
  const edges = Array.isArray(doc.edges) ? doc.edges : [];
  const traced = new Set(edges.filter((e) => isObj(e) && get(e, 'edge_type') === 'TRACES_TO' && typeof get(e, 'from') === 'string')
    .map((e) => e.from));
  const refuted = new Set(edges.filter((e) => isObj(e) && get(e, 'edge_type') === 'REFUTES' && typeof get(e, 'to') === 'string')
    .map((e) => e.to));
  const extAll = Array.isArray(doc.external_edges) ? doc.external_edges : [];
  const incoming = (kind) => { // v4.19: a aresta declarada aqui que chega a um nó local
    const got = new Set(edges.filter((e) => isObj(e) && get(e, 'edge_type') === kind && typeof get(e, 'to') === 'string')
      .map((e) => e.to));
    for (const e of extAll) {
      if (isObj(e) && get(e, 'edge_type') === kind && isExternal(get(e, 'from'))
          && typeof get(e, 'to') === 'string' && !isExternal(get(e, 'to'))) got.add(e.to);
    }
    return got;
  };
  const supported = incoming('SUPPORTS');
  const supersededIn = incoming('SUPERSEDES');
  const byId = new Map();
  for (const n of located(doc, 'nodes')) if (typeof get(n, 'id') === 'string' && !byId.has(n.id)) byId.set(n.id, n);
  const answers = (e) => { // v4.29: a aresta deste grafo pela qual um nó já respondeu a pergunta
    const a = typeof get(e, 'from') === 'string' ? byId.get(e.from) : undefined;
    if (a === undefined || typeof get(e, 'to') !== 'string') return false;
    if (get(e, 'edge_type') === 'SUPERSEDES') return !['open', 'refuted', 'superseded'].includes(get(a, 'status'));
    return ['SUPPORTS', 'TRACES_TO'].includes(get(e, 'edge_type')) && get(a, 'node_type') === 'decision'
      && get(a, 'status') === 'done';
  };
  const answered = new Set(edges.filter((e) => isObj(e) && answers(e)).map((e) => e.to));
  if (corpus !== null && corpus !== undefined) { // v4.5: a REFUTES que chega de outro grafo, só com o corpus (a ponta externa conferida)
    const ext = Array.isArray(doc.external_edges) ? doc.external_edges : [];
    for (const e of ext) {
      if (isObj(e) && get(e, 'edge_type') === 'REFUTES' && isExternal(get(e, 'from'))
          && typeof get(e, 'to') === 'string' && !isExternal(get(e, 'to'))) refuted.add(e.to);
    }
  }
  for (const n of located(doc, 'nodes')) {
    const prov = isObj(get(n, 'provenance')) ? n.provenance : {};
    const method = get(prov, 'method');
    if (get(n, 'plane') === 'PROD'
        && (get(n, 'evidence_class') === 'testimony' || (typeof method === 'string' && TESTIMONY_METHOD.test(method)))) {
      out.push('integrity.testimony-in-prod');
    }
    const vf = get(n, 'valid_from');
    const va = get(n, 'verified_at');
    if (typeof vf === 'string' && typeof va === 'string' && ISO_PREFIX.test(vf) && ISO_PREFIX.test(va)) {
      const k = Math.min(vf.length, va.length);
      if (va.slice(0, k) < vf.slice(0, k)) out.push('integrity.verified-before-fact');
    }
    const trace = get(n, 'trace');
    if (get(n, 'node_type') === 'decision' && !['superseded', 'refuted'].includes(get(n, 'status'))
        && !(typeof trace === 'string' && !PY_BLANK.test(trace)) && !Object.keys(prov).length
        && !(typeof get(n, 'id') === 'string' && traced.has(n.id))) {
      out.push('integrity.untraced-decision');
    }
    const status = get(n, 'status');
    if (typeof get(n, 'id') === 'string' && refuted.has(n.id) && !['superseded', 'refuted'].includes(status)
        && !(status === 'done' && get(n, 'node_type') === 'question')) {
      out.push('integrity.refutes-unreconciled');
    }
    const nid = typeof get(n, 'id') === 'string' ? n.id : null;
    const narrative = get(n, 'narrative');
    if (get(n, 'node_type') === 'decision' && status === 'done'
        && !(typeof narrative === 'string' && !PY_BLANK.test(narrative)) && !supported.has(nid)) {
      out.push('integrity.bare-decision');
    }
    if (status === 'superseded' && !supersededIn.has(nid)) out.push('integrity.superseded-without-successor');
    if (get(n, 'node_type') === 'question' && !['done', 'superseded', 'refuted'].includes(status) && answered.has(nid)) {
      out.push('integrity.answered-question-open');
    }
    if (typeof trace === 'string' && !PY_BLANK.test(trace) && !traceIsAnchor(trace)) out.push('integrity.trace-not-a-path');
  }
  for (const e of edges) { // v4.30: a seta invertida, só entre nós deste grafo
    if (!isObj(e) || get(e, 'edge_type') !== 'SUPPORTS') continue;
    const a = typeof get(e, 'from') === 'string' ? byId.get(e.from) : undefined;
    const b = typeof get(e, 'to') === 'string' ? byId.get(e.to) : undefined;
    if (a !== undefined && b !== undefined && INVERTED_SUPPORTS_FROM.includes(get(a, 'node_type'))
        && get(b, 'node_type') === 'evidence') out.push('integrity.inverted-supports');
  }
  return out.concat(criterionCodes(doc), termCodes(doc), termConditionCodes(doc), validFromCodes(doc),
    measurementCodes(doc), decisionThemeCodes(doc), verificationCodes(doc));
}

/** A data do fato (v4.28), a valid_from_located da referência: integrity.web-evidence-without-valid-from (evidence com
 * impact 4 ou mais e provenance.locality web, sem valid_from e sem x_valid_from_status em unknown ou none),
 * integrity.valid-from-status-conflict (o status declarado junto com valid_from) e
 * integrity.valid-from-status-none-on-evidence (none numa evidence). valid_from null conta como ausente; o impact que
 * não é número não conta como 4 ou mais. */
export function validFromCodes(doc) {
  const out = [];
  for (const n of located(doc, 'nodes')) {
    const status = get(n, 'x_valid_from_status');
    const declared = status === 'unknown' || status === 'none';
    const vf = get(n, 'valid_from');
    const hasDate = vf !== undefined && vf !== null;
    const prov = isObj(get(n, 'provenance')) ? get(n, 'provenance') : {};
    const impact = get(n, 'impact');
    const high = typeof impact === 'number' && impact >= 4;
    if (get(n, 'node_type') === 'evidence' && get(prov, 'locality') === 'web' && high && !hasDate && !declared) {
      out.push('integrity.web-evidence-without-valid-from');
    }
    if (declared && hasDate) out.push('integrity.valid-from-status-conflict');
    if (status === 'none' && get(n, 'node_type') === 'evidence') out.push('integrity.valid-from-status-none-on-evidence');
  }
  return out;
}

const TEXT_LOCATOR = new RegExp('^(line|char)=(?:([0-9]+)(?:,([0-9]*))?|,([0-9]+))'
  + "(?:;length=[0-9]+(?:,[A-Za-z0-9!#$%&'+^_`{}~-]+)?)*$");

/** O locator text (RFC 5147, contrato v4.17) cabe no texto? (text_in_range do kg_trace.py): true, false, ou null quando
 * o locator não segue a gramática da norma. Posições contadas a partir de 0, como fronteiras, de 0 ao número de linhas
 * (line) ou de caracteres (char), com cada quebra de linha, CRLF, LF ou CR, contada como um caractere (RFC 5147 §4.1).
 * O char conta code points, não unidades UTF-16: um emoji é um caractere, como no Python, e não dois, como no length
 * do JS. O ;length= da norma é aceito e não é conferido. */
export function textInRange(text, locator) {
  const m = typeof locator === 'string' ? TEXT_LOCATOR.exec(locator) : null;
  if (!m || typeof text !== 'string') return null;
  const norm = text.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
  let total;
  if (m[1] === 'line') {
    total = (norm.match(/\n/g) || []).length + (norm && !norm.endsWith('\n') ? 1 : 0);
  } else {
    total = Array.from(norm).length;
  }
  let start;
  let end;
  if (m[2] === undefined) {
    [start, end] = [0, Number(m[4])];
  } else {
    start = Number(m[2]);
    end = m[3] === undefined ? start : m[3] === '' ? total : Number(m[3]);
  }
  return start >= 0 && start <= end && end <= total;
}

const MAX_SAFE = 2 ** 53 - 1;
const LONE_SURROGATE = /[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]/;

/** A serialização canônica de um valor do modelo pela RFC 8785 (JCS), a mesma do jcs do leitor de referência (o do
 * kg_criterion): chaves em ordem de unidades UTF-16 (a ordem padrão do sort do JS, que é a do JCS), sem espaços, números e
 * strings pelo JSON.stringify, que já é a forma do ECMAScript. Lança erro, como a norma pede, para o que não tem forma
 * JCS: o surrogate solto, o número de valor inteiro fora de ±(2^53−1) (o leitor não distingue 1e300 do inteiro), o não
 * finito e o que não é JSON (os bytes do !!binary, o marcador de não finito, undefined). */
export function jcs(value) {
  if (value === null || typeof value === 'boolean') return JSON.stringify(value);
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) throw new Error('NaN or infinity has no JCS form');
    if (Number.isInteger(value) && Math.abs(value) > MAX_SAFE) throw new Error('an integer outside ±(2^53−1) has no JCS form');
    return JSON.stringify(value);
  }
  if (typeof value === 'string') {
    if (LONE_SURROGATE.test(value)) throw new Error('a lone surrogate has no JCS form');
    return JSON.stringify(value);
  }
  if (Array.isArray(value)) return `[${value.map(jcs).join(',')}]`;
  if (isObj(value)) {
    return `{${Object.keys(value).sort().map((k) => {
      if (LONE_SURROGATE.test(k)) throw new Error('a lone surrogate has no JCS form');
      return `${JSON.stringify(k)}:${jcs(value[k])}`;
    }).join(',')}}`;
  }
  throw new Error('a value with no JSON form has no JCS form');
}

/** A forma canônica (JCS) do nó node_id do documento, sobre a qual o provenance.node_sha256 (contrato v4.18) é o
 * SHA-256 em hex minúsculo; null quando o nó não existe, se repete ou não tem forma JCS (como o node_digest da
 * referência). O núcleo não carrega hash (roda num bundle de React Native): quem chama aplica o SHA-256 da plataforma
 * (crypto.subtle, node:crypto) sobre o UTF-8 desta string. */
export function nodeCanonical(doc, nodeId) {
  const nodes = (isObj(doc) && Array.isArray(doc.nodes) ? doc.nodes : []).filter((n) => isObj(n) && n.id === nodeId);
  if (nodes.length !== 1) return null;
  try {
    return jcs(nodes[0]);
  } catch {
    return null;
  }
}

/** integrity.term-notation-duplicate (v4.14), só entre nós do mesmo grafo (term_located da referência): dois nós vivos
 * com x_term no mesmo esquema (x_term.scheme ou, sem ele, o grafo, de nome meta.id) e com a mesma notation; o aviso cai em cada nó
 * depois do primeiro. A notation se compara exata. */
export function termCodes(doc) {
  const out = [];
  const seen = new Set();
  const meta = isObj(get(doc, 'meta')) ? doc.meta : {};
  const graph = typeof get(meta, 'id') === 'string' && meta.id ? meta.id : null; // o esquema do grafo tem o nome do meta.id
  for (const n of located(doc, 'nodes')) {
    const term = get(n, 'x_term');
    if (!isObj(term) || ['superseded', 'refuted'].includes(get(n, 'status'))) continue;
    const notation = get(term, 'notation');
    const scheme = get(term, 'scheme');
    if (typeof notation !== 'string' || !notation) continue;
    const key = JSON.stringify([typeof scheme === 'string' && scheme ? scheme : graph, notation]);
    if (seen.has(key)) out.push('integrity.term-notation-duplicate');
    seen.add(key);
  }
  return out;
}

/** integrity.term-condition-field-duplicate (v4.27), a term_condition_located da referência: o mesmo field duas vezes no
 * scope.when de um sinônimo do x_term, em qualquer nó e em qualquer level; o aviso cai a cada repetição depois da
 * primeira. Só conta o field em texto. */
export function termConditionCodes(doc) {
  const out = [];
  for (const n of located(doc, 'nodes')) {
    const term = get(n, 'x_term');
    const labels = isObj(term) ? get(term, 'labels') : undefined;
    for (const lab of Array.isArray(labels) ? labels : []) {
      const scope = isObj(lab) ? get(lab, 'scope') : undefined;
      const when = isObj(scope) ? get(scope, 'when') : undefined;
      const seen = new Set();
      for (const cond of Array.isArray(when) ? when : []) {
        const field = isObj(cond) ? get(cond, 'field') : undefined;
        if (typeof field !== 'string') continue;
        if (seen.has(field)) out.push('integrity.term-condition-field-duplicate');
        seen.add(field);
      }
    }
  }
  return out;
}

// A data ou a data-hora RFC 3339 dos perfis do critério (v4.12), a mesma regex do schema SHOULD (STAMP da referência).
const STAMP = new RegExp('^([0-9]{4})-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])'
  + '(?:[Tt]([01][0-9]|2[0-3]):([0-5][0-9]):([0-5][0-9]|60)(?:\\.([0-9]+))?([Zz]|([+-])([01][0-9]|2[0-3]):([0-5][0-9])))?$');

/** Os dias desde 1970-01-01 no calendário gregoriano proléptico (_days da referência), só com inteiros. */
function civilDays(y0, m, d) {
  const y = y0 - (m <= 2 ? 1 : 0);
  const era = Math.floor((y >= 0 ? y : y - 399) / 400);
  const yoe = y - era * 400;
  const doy = Math.floor((153 * (m + (m > 2 ? -3 : 9)) + 2) / 5) + d - 1;
  return era * 146097 + yoe * 365 + Math.floor(yoe / 4) - Math.floor(yoe / 100) + doy - 719468;
}

/** O match de STAMP com o dia que existe no calendário; null fora da forma ou num dia que não existe (_stamp). */
function stamp(value) {
  const mt = typeof value === 'string' ? STAMP.exec(value) : null;
  if (!mt) return null;
  const [y, m, d] = [1, 2, 3].map((i) => Number(mt[i]));
  const leap = y % 4 === 0 && (y % 100 !== 0 || y % 400 === 0);
  return d <= [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][m - 1] ? mt : null;
}

/** [segundos desde 1970 em UTC, fração em dígitos sem zero à direita] de uma data-hora de STAMP (_instant). */
function instant(mt) {
  const [y, mo, d, h, mi, sec] = [1, 2, 3, 4, 5, 6].map((i) => Number(mt[i]));
  const off = mt[9] === undefined ? 0 : (mt[9] === '+' ? 1 : -1) * (Number(mt[10]) * 60 + Number(mt[11]));
  return [civilDays(y, mo, d) * 86400 + h * 3600 + mi * 60 + sec - off * 60, (mt[7] || '').replace(/0+$/, '')];
}

/** 'post-hoc', 'unknown' ou null entre o measured_at de um resultado e o registered_at da versão citada
 * (measured_order da referência): as duas com hora, o instante; as duas só data, o dia escrito; uma só data, o dia em
 * UTC com um dia de folga, que é indecidível. */
export function measuredOrder(measured, registered) {
  const mm = stamp(measured);
  const mr = stamp(registered);
  if (!mm || !mr) return null;
  if (mm[4] !== undefined && mr[4] !== undefined) {
    const im = instant(mm);
    const ir = instant(mr);
    if (im[0] !== ir[0]) return im[0] < ir[0] ? 'post-hoc' : null;
    return im[1].padEnd(ir[1].length, '0') < ir[1].padEnd(im[1].length, '0') ? 'post-hoc' : null;
  }
  const day = (mt) => (mt[4] !== undefined ? Math.floor(instant(mt)[0] / 86400) : civilDays(Number(mt[1]), Number(mt[2]), Number(mt[3])));
  const gap = day(mm) - day(mr);
  if (mm[4] === undefined && mr[4] === undefined) return gap < 0 ? 'post-hoc' : gap === 0 ? 'unknown' : null;
  return gap <= -2 ? 'post-hoc' : gap <= 1 ? 'unknown' : null;
}

/** Os ids das versões num ciclo de amends, em tempo linear (_amends_cycles da referência). */
function amendsCycles(criteria) {
  const seen = new Set();
  const cycles = new Set();
  for (const start of criteria.keys()) {
    const path = [];
    const pos = new Map();
    let cur = start;
    while (typeof cur === 'string' && criteria.has(cur) && !seen.has(cur)) {
      seen.add(cur);
      pos.set(cur, path.length);
      path.push(cur);
      cur = get(criteria.get(cur), 'amends');
    }
    if (typeof cur === 'string' && pos.has(cur)) for (const id of path.slice(pos.get(cur))) cycles.add(id);
  }
  return cycles;
}

/** Os avisos do critério pré-registrado (v4.12), só entre nós do mesmo grafo (criterion_located da referência):
 * integrity.criterion-unknown, integrity.criterion-amends-mismatch, integrity.criterion-sha-mismatch,
 * integrity.measured-post-hoc e integrity.measured-order-unknown. O leitor não calcula hash nem lê o corpus. */
export function criterionCodes(doc) {
  const out = [];
  const criteria = new Map();
  for (const n of located(doc, 'nodes')) {
    if (typeof get(n, 'id') === 'string' && isObj(get(n, 'x_criterion')) && !criteria.has(n.id)) criteria.set(n.id, n.x_criterion);
  }
  const cycles = amendsCycles(criteria);
  for (const n of located(doc, 'nodes')) {
    const crit = get(n, 'x_criterion');
    if (isObj(crit) && typeof get(crit, 'amends') === 'string') {
      const prior = criteria.get(crit.amends);
      if (prior === undefined) out.push('integrity.criterion-unknown');
      else if ((typeof get(crit, 'id') === 'string' && typeof get(prior, 'id') === 'string' && crit.id !== prior.id)
               || cycles.has(get(n, 'id'))) {
        out.push('integrity.criterion-amends-mismatch');
      }
    }
    const under = get(n, 'x_measured_under');
    if (!isObj(under) || !Array.isArray(get(under, 'criteria'))) continue;
    for (const item of under.criteria) {
      const ref = isObj(item) ? get(item, 'criterion') : null;
      if (typeof ref !== 'string' || isExternal(ref)) continue; // a citação externa é do kg_criterion.py
      const target = criteria.get(ref);
      if (target === undefined) { out.push('integrity.criterion-unknown'); continue; }
      if (typeof get(item, 'sha256') === 'string' && typeof get(target, 'sha256') === 'string' && item.sha256 !== target.sha256) {
        out.push('integrity.criterion-sha-mismatch');
      }
      const sameRound = typeof get(under, 'round') === 'string' && get(under, 'round') === get(target, 'round');
      const order = measuredOrder(get(under, 'measured_at'), get(target, 'registered_at'));
      if (sameRound || order === 'post-hoc') out.push('integrity.measured-post-hoc');
      else if (order === 'unknown') out.push('integrity.measured-order-unknown');
    }
  }
  return out;
}

/** O nó de medição (v4.31), a measurement_located da referência, em qualquer nó com x_measurement em mapa:
 * integrity.measurement-without-rule (sem x_measured_under com ao menos um critério),
 * integrity.measurement-window-inverted (window.from depois de window.to, só quando a ordem é certa, pela regra do
 * measuredOrder: o to no lugar do measured_at e o from no do registered_at) e integrity.measurement-fp-exceeds-sample
 * (fp_sample.false_positives maior que fp_sample.n, os dois inteiros). Valor de tipo errado já alerta no perfil. */
export function measurementCodes(doc) {
  const out = [];
  for (const n of located(doc, 'nodes')) {
    const meas = get(n, 'x_measurement');
    if (!isObj(meas)) continue;
    const under = get(n, 'x_measured_under');
    const crit = isObj(under) ? get(under, 'criteria') : undefined;
    if (!(Array.isArray(crit) && crit.length)) out.push('integrity.measurement-without-rule');
    const win = get(meas, 'window');
    if (isObj(win) && measuredOrder(get(win, 'to'), get(win, 'from')) === 'post-hoc') {
      out.push('integrity.measurement-window-inverted');
    }
    const sample = get(meas, 'fp_sample');
    if (isObj(sample)) {
      const size = get(sample, 'n');
      const fps = get(sample, 'false_positives');
      if (Number.isInteger(size) && Number.isInteger(fps) && fps > size) out.push('integrity.measurement-fp-exceeds-sample');
    }
  }
  return out;
}

// v4.32: o tema do x_decision, na forma de slug do meta.slug (sem a flag m, o $ não aceita a quebra de linha no fim)
const DECISION_THEME = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;

/** O ledger de decisões (v4.32), a decision_theme_located da referência: integrity.decision-theme-without-supersedes,
 * um por par de decisions done com o mesmo x_decision.theme (na forma de slug, comparado exato) e id em texto, sem
 * caminho de SUPERSEDES entre elas em nenhum sentido, contado só na lista edges e transitivo (A -> B -> C cobre A e C;
 * A -> B <- C não cobre). O aviso vai ao nó mais novo (o de verified_at certamente posterior pelo measuredOrder, ou o
 * declarado depois); aqui só o código conta. */
export function decisionThemeCodes(doc) {
  const cands = [];
  for (const n of located(doc, 'nodes')) {
    const dec = get(n, 'x_decision');
    const nid = get(n, 'id');
    const theme = isObj(dec) ? get(dec, 'theme') : null;
    if (get(n, 'node_type') === 'decision' && get(n, 'status') === 'done' && typeof nid === 'string' && nid
        && typeof theme === 'string' && DECISION_THEME.test(theme)) cands.push([nid, theme]);
  }
  if (cands.length < 2) return [];
  const succ = new Map();
  for (const e of located(doc, 'edges')) {
    const a = get(e, 'from');
    const b = get(e, 'to');
    if (get(e, 'edge_type') === 'SUPERSEDES' && typeof a === 'string' && typeof b === 'string') {
      if (!succ.has(a)) succ.set(a, new Set());
      succ.get(a).add(b);
    }
  }
  const reaches = (src, dst) => {
    const seen = new Set([src]);
    const stack = [src];
    while (stack.length) {
      for (const nxt of succ.get(stack.pop()) || []) {
        if (nxt === dst) return true;
        if (!seen.has(nxt)) { seen.add(nxt); stack.push(nxt); }
      }
    }
    return false;
  };
  const out = [];
  for (let i = 0; i < cands.length; i++) {
    for (let j = i + 1; j < cands.length; j++) {
      const [ida, ta] = cands[i];
      const [idb, tb] = cands[j];
      if (ta !== tb || ida === idb || reaches(ida, idb) || reaches(idb, ida)) continue;
      out.push('integrity.decision-theme-without-supersedes');
    }
  }
  return out;
}

// v4.33: a aresta da verificação para a entrega (o VERIFICATION_DELIVERY da referência)
const VERIFICATION_DELIVERY = ['SUPPORTS', 'REFUTES', 'TRACES_TO'];
// v4.34: o texto não vazio do perfil, a mesma classe do pattern do schema SHOULD (a VERIFICATION_TEXT da referência)
const VERIFICATION_TEXT = /[^\t\n\u000b\f\r \u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000\ufeff]/u;

/** O perfil de verificação (v4.33), a verification_located da referência, num nó evidence vivo (nem superseded nem
 * refuted) com x_verification em mapa e id em texto, pelas arestas que saem dele na lista edges e nas external_edges:
 * integrity.verification-without-delivery (nenhuma SUPPORTS, REFUTES ou TRACES_TO sai dele) ou, com alguma,
 * integrity.verification-verdict-edge-mismatch (confirmed com REFUTES; diverged sem REFUTES ou com SUPPORTS;
 * unverifiable com SUPPORTS ou REFUTES). Um de aresta por nó; o verdict fora do enum não é comparado. Desde o v4.34, mais
 * integrity.verification-diverged-without-third-party (diverged, external_truth em texto não vazio e external_relation
 * self ou organization), que olha só o nó; sem external_truth válido ou sem external_relation, nada alerta. */
export function verificationCodes(doc) {
  const nodes = located(doc, 'nodes').filter((n) => get(n, 'node_type') === 'evidence' && isObj(get(n, 'x_verification'))
    && !['superseded', 'refuted'].includes(get(n, 'status')) && typeof get(n, 'id') === 'string' && get(n, 'id'));
  if (!nodes.length) return [];
  const leaving = new Map();
  for (const key of ['edges', 'external_edges']) {
    for (const e of located(doc, key)) {
      const a = get(e, 'from');
      const kind = get(e, 'edge_type');
      if (typeof a === 'string' && VERIFICATION_DELIVERY.includes(kind)) {
        if (!leaving.has(a)) leaving.set(a, new Set());
        leaving.get(a).add(kind);
      }
    }
  }
  const out = [];
  for (const n of nodes) {
    const kinds = leaving.get(n.id) || new Set();
    const verdict = get(n.x_verification, 'verdict');
    if (!kinds.size) out.push('integrity.verification-without-delivery');
    else if ((verdict === 'confirmed' && kinds.has('REFUTES'))
             || (verdict === 'diverged' && (!kinds.has('REFUTES') || kinds.has('SUPPORTS')))
             || (verdict === 'unverifiable' && (kinds.has('SUPPORTS') || kinds.has('REFUTES')))) {
      out.push('integrity.verification-verdict-edge-mismatch');
    }
    const truth = get(n.x_verification, 'external_truth');
    if (verdict === 'diverged' && typeof truth === 'string' && VERIFICATION_TEXT.test(truth)
        && ['self', 'organization'].includes(get(n.x_verification, 'external_relation'))) {
      out.push('integrity.verification-diverged-without-third-party');
    }
  }
  return out;
}

/** Os avisos do perfil JSON no .kg.yaml (yaml_profile_warnings): no .kg.json eles são MUST e reprovam antes. */
export function yamlProfileCodes(doc) {
  const out = [];
  if (containsValue(doc, isUnsafeInteger)) out.push('yaml.unsafe-integer');
  if (hasLoneSurrogate(doc)) out.push('yaml.lone-surrogate');
  if (collectionDepth(doc) > PROFILE_DEPTH) out.push('yaml.depth-over-128');
  return out;
}

/** Os códigos SHOULD de um texto (warnings da referência), ordenados e sem repetição: o que o schema SHOULD acusa e o
 * MUST não, a data sem aspas e os avisos do perfil (só no .kg.yaml) e os de coerência. Texto que não parseia não
 * recebe aviso. */
export function warnings(text, validate, validateShould, { format = 'yaml', corpus = null } = {}) {
  const parsed = parse(text, format);
  return parsed.code ? [] : warningsOf(parsed, validate, validateShould, format, null, corpus);
}

// Os avisos de um texto já parseado. mustOccurrences: as ocorrências form.* do MUST, se quem chama já as tem (o
// verdictOf, para não validar duas vezes).
function warningsOf(parsed, validate, validateShould, format, mustOccurrences = null, corpus = null) {
  const { doc } = parsed;
  let must = mustOccurrences;
  if (must === null) {
    must = new Set();
    if (!validate(doc)) for (const err of validate.errors || []) for (const c of formCodes(err, doc)) must.add(occurrenceKey(err, c));
  }
  const out = new Set();
  if (!validateShould(doc)) for (const err of validateShould.errors || []) for (const c of formCodes(err, doc)) if (!must.has(occurrenceKey(err, c))) out.add(c);
  if (format !== 'json') {
    if (parsed.unquotedDate) out.add('yaml.unquoted-date');
    for (const c of yamlProfileCodes(doc)) out.add(c);
  }
  for (const c of coherenceCodes(doc, corpus)) out.add(c);
  return [...out].sort();
}

/** A linha do contrato de runner para um texto: { verdict, codes, warnings, detail }. Sem validateShould, warnings
 * é null: o leitor não mediu o SHOULD. */
export function verdictOf(text, validate, opts = {}) {
  const { format = 'yaml', corpus = null, validateShould = null } = opts;
  const parsed = parse(text, format); // um parse só para o MUST e o SHOULD (o parse é quase todo o custo)
  if (parsed.code) {
    return { verdict: 'reject', codes: [parsed.code], warnings: validateShould ? [] : null, detail: '' };
  }
  const { codes: found, mustForm } = docCodesWithForm(parsed.doc, validate, corpus, format);
  const warned = validateShould ? warningsOf(parsed, validate, validateShould, format, mustForm, corpus) : null;
  return { verdict: found.length ? 'reject' : 'accept', codes: found, warnings: warned, detail: '' };
}
