#!/usr/bin/env python3
"""Generate json/toml/yaml/regex gate samples (self-written)."""
import pathlib
B = pathlib.Path(__file__).parent.parent
S = B / "samples"

PRELUDE_EXTERNS = [
    ("sa_print_bytes", "&msg: ptr, len: u64", "void"),
    ("sa_fmt_i64", "v: i64, base: i64", "u64"),
    ("sa_fmt_f64_shortest", "v: f64", "u64"),
    ("sa_fmt_buffer_data", "h: u64", "ptr"),
    ("sa_fmt_buffer_len", "h: u64", "u64"),
    ("sa_fmt_buffer_free", "h: u64", "i64"),
]

SHOW = '''
@show_i(v: i64) -> void:
L_ENTRY:
    fh = call @sa_fmt_i64(v, 10)
    !v
    fp = call @sa_fmt_buffer_data(fh)
    fl = call @sa_fmt_buffer_len(fh)
    call @sa_print_bytes(&fp, fl)
    !fp
    !fl
    call @sa_print_bytes(&NL, 1)
    fr = call @sa_fmt_buffer_free(fh)
    !fr
    !fh
    return
@show_f(v: f64) -> void:
L_ENTRY:
    fh = call @sa_fmt_f64_shortest(v)
    !v
    fp = call @sa_fmt_buffer_data(fh)
    fl = call @sa_fmt_buffer_len(fh)
    call @sa_print_bytes(&fp, fl)
    !fp
    !fl
    call @sa_print_bytes(&NL, 1)
    fr = call @sa_fmt_buffer_free(fh)
    !fr
    !fh
    return
@show_s(p: ptr, len: u64) -> void:
L_ENTRY:
    call @sa_print_bytes(&p, len)
    !p
    !len
    call @sa_print_bytes(&NL, 1)
    return
'''

class Gen:
    def __init__(self, externs, consts):
        self.externs = PRELUDE_EXTERNS + externs
        self.consts = dict(consts)
        self.consts.setdefault("NL", "\n")
        self.lines = []
        self.n = 0
        self.live = []
    def v(self):
        self.n += 1
        return f"v{self.n}"
    def emit(self, s):
        self.lines.append("    " + s)
    def call_show_i(self, expr):
        x = self.v()
        self.emit(f"{x} = call {expr}")
        self.emit(f"call @show_i({x})")
        self.emit(f"!{x}")
        return x
    def call_keep(self, expr):
        x = self.v()
        self.emit(f"{x} = call {expr}")
        self.live.append(x)
        return x
    def show_i(self, x):
        self.emit(f"call @show_i({x})")
    def show_f(self, x):
        self.emit(f"call @show_f({x})")
    def const_len(self, name):
        return len(self.consts[name].encode())
    def out_call(self, expr, load_ty="u64", show="i"):
        """expr contains {out} placeholder for slot var."""
        slot = self.v()
        self.emit(f"{slot} = stack_alloc 8")
        self.emit(f"store {slot}+0, 0 as i64")
        r = self.v()
        self.emit(f"{r} = call {expr.format(out=slot)}")
        self.emit(f"call @show_i({r})")
        self.emit(f"!{r}")
        val = self.v()
        self.emit(f"{val} = load {slot}+0 as {load_ty}")
        if show == "i":
            self.emit(f"call @show_i({val})")
        elif show == "f":
            self.emit(f"call @show_f({val})")
        self.emit(f"!{slot}")
        return val
    def out_str_call(self, expr):
        """expr contains {op} {ol} placeholders."""
        sp = self.v(); sl = self.v()
        self.emit(f"{sp} = stack_alloc 8")
        self.emit(f"{sl} = stack_alloc 8")
        self.emit(f"store {sp}+0, 0 as i64")
        self.emit(f"store {sl}+0, 0 as i64")
        r = self.v()
        self.emit(f"{r} = call {expr.format(op=sp, ol=sl)}")
        self.emit(f"call @show_i({r})")
        self.emit(f"!{r}")
        pv = self.v(); lv = self.v()
        self.emit(f"{pv} = load {sp}+0 as ptr")
        self.emit(f"{lv} = load {sl}+0 as u64")
        self.emit(f"call @show_s({pv}, {lv})")
        self.emit(f"!{pv}")
        self.emit(f"!{lv}")
        self.emit(f"!{sp}")
        self.emit(f"!{sl}")
    def render(self):
        out = []
        for name, params, ret in self.externs:
            out.append(f"@extern {name}({params}) -> {ret}")
        for name, text in self.consts.items():
            esc = (text.replace("\\", "\\\\").replace('"', '\\"')
                   .replace("\n", "\\n").replace("\t", "\\t")
                   .replace("\r", "\\r"))
            out.append(f'@const {name} = utf8:"{esc}"')
        out.append(SHOW)
        out.append("@main() -> i32:")
        out.append("L_ENTRY:")
        out.extend(self.lines)
        for x in reversed(self.live):
            out.append(f"    !{x}")
        out.append("    return 0")
        return "\n".join(out) + "\n"

def path(g, name):
    return f"&{name}, {g.const_len(name)}"

# ---------------- json ----------------
def json_sample():
    ext = [
        ("sa_json_parse", "&p: ptr, len: u64", "u64"),
        ("sa_json_kind", "h: u64", "u64"),
        ("sa_json_object_get", "h: u64, &k: ptr, klen: u64, out: ptr", "i64"),
        ("sa_json_array_get", "h: u64, idx: i64, out: ptr", "i64"),
        ("sa_json_object_key_at", "h: u64, idx: i64, op: ptr, ol: ptr", "i64"),
        ("sa_json_object_get_string", "h: u64, &k: ptr, klen: u64, op: ptr, ol: ptr", "i64"),
        ("sa_json_object_get_bool", "h: u64, &k: ptr, klen: u64, out: ptr", "i64"),
        ("sa_json_as_bool", "h: u64, out: ptr", "i64"),
        ("sa_json_object_get_i64", "h: u64, &k: ptr, klen: u64, out: ptr", "i64"),
        ("sa_json_as_i64", "h: u64, out: ptr", "i64"),
        ("sa_json_object_get_f64", "h: u64, &k: ptr, klen: u64, out: ptr", "i64"),
        ("sa_json_as_f64", "h: u64, out: ptr", "i64"),
        ("sa_json_object_set_string", "h: u64, &k: ptr, klen: u64, &d: ptr, dlen: u64", "i64"),
        ("sa_json_object_set_i64", "h: u64, &k: ptr, klen: u64, v: i64", "i64"),
        ("sa_json_object_set_f64", "h: u64, &k: ptr, klen: u64, v: f64", "i64"),
        ("sa_json_object_set_bool", "h: u64, &k: ptr, klen: u64, v: i64", "i64"),
        ("sa_json_object_set_null", "h: u64, &k: ptr, klen: u64", "i64"),
        ("sa_json_object_set_node", "h: u64, &k: ptr, klen: u64, ch: u64", "i64"),
        ("sa_json_object_remove", "h: u64, &k: ptr, klen: u64", "i64"),
        ("sa_json_array_push_string", "h: u64, &d: ptr, dlen: u64", "i64"),
        ("sa_json_array_push_i64", "h: u64, v: i64", "i64"),
        ("sa_json_array_push_f64", "h: u64, v: f64", "i64"),
        ("sa_json_array_push_bool", "h: u64, v: i64", "i64"),
        ("sa_json_array_push_null", "h: u64", "i64"),
        ("sa_json_array_push_node", "h: u64, ch: u64", "i64"),
        ("sa_json_string_ptr", "h: u64", "ptr"),
        ("sa_json_string_len", "h: u64", "u64"),
        ("sa_json_value_count", "h: u64, out: ptr", "i64"),
        ("sa_json_free", "h: u64", "i64"),
        ("sa_json_stringify", "h: u64, out: ptr", "i64"),
        ("sa_json_buffer_data", "h: u64", "ptr"),
        ("sa_json_buffer_len", "h: u64", "u64"),
        ("sa_json_buffer_free", "h: u64", "i64"),
        ("sa_json_writer_new", "ws: i64, x: i64, sa: i64, esc: i64, np: i64, out: ptr", "i64"),
        ("sa_json_writer_begin_object", "w: u64", "i64"),
        ("sa_json_writer_begin_array", "w: u64", "i64"),
        ("sa_json_writer_write_bool", "w: u64, v: i64", "i64"),
        ("sa_json_writer_write_i64", "w: u64, v: i64", "i64"),
        ("sa_json_writer_write_f64", "w: u64, v: f64", "i64"),
        ("sa_json_writer_write_string", "w: u64, &d: ptr, dlen: u64", "i64"),
        ("sa_json_writer_write_null", "w: u64", "i64"),
        ("sa_json_writer_write_node", "w: u64, nh: u64", "i64"),
        ("sa_json_writer_end_object", "w: u64", "i64"),
        ("sa_json_writer_end_array", "w: u64", "i64"),
        ("sa_json_writer_object_field", "w: u64, &k: ptr, klen: u64", "i64"),
        ("sa_json_writer_field_string", "w: u64, &k: ptr, klen: u64, &d: ptr, dlen: u64", "i64"),
        ("sa_json_writer_field_bool", "w: u64, &k: ptr, klen: u64, v: i64", "i64"),
        ("sa_json_writer_field_i64", "w: u64, &k: ptr, klen: u64, v: i64", "i64"),
        ("sa_json_writer_field_f64", "w: u64, &k: ptr, klen: u64, v: f64", "i64"),
        ("sa_json_writer_field_null", "w: u64, &k: ptr, klen: u64", "i64"),
        ("sa_json_writer_field_node", "w: u64, &k: ptr, klen: u64, nh: u64", "i64"),
        ("sa_json_writer_finish", "w: u64, out: ptr", "i64"),
        ("sa_json_writer_finish_buffer", "w: u64", "u64"),
        ("sa_json_writer_free", "w: u64", "i64"),
        ("sa_json_scanner_new", "out: ptr", "i64"),
        ("sa_json_scanner_feed", "h: u64, &d: ptr, dlen: u64", "i64"),
        ("sa_json_scanner_end_input", "h: u64", "i64"),
        ("sa_json_scanner_next", "h: u64, tok: ptr", "i64"),
        ("sa_json_scanner_free", "h: u64", "i64"),
        ("sa_json_stream_new", "&p: ptr, len: u64", "u64"),
        ("sa_json_stream_next", "h: u64", "u64"),
        ("sa_json_stream_get_slice_ptr", "h: u64", "ptr"),
        ("sa_json_stream_get_slice_len", "h: u64", "u64"),
        ("sa_json_stream_free", "h: u64", "i64"),
    ]
    consts = {
        "DOC": '{"name":"bear\\nX\\u00e9","n":42,"f":1.5,"b":true,"z":null,'
               '"arr":[1,"two",3.25,false],"obj":{"x":-7},'
               '"big":9223372036854775807,"exp":1e3,"neg":-0.25}',
        "BAD": '{"a":}',
        "K_NAME": "name", "K_N": "n", "K_F": "f", "K_B": "b",
        "K_ARR": "arr", "K_OBJ": "obj", "K_MISS": "missing",
        "K_NEW": "newkey", "K_COPY": "copy", "K_INF": "infv",
        "V_HELLO": "hello\tX", "V_WORD": "word",
        "FEED1": '{"a": [1, "tw', "FEED2": 'o", true]}',
        "STREAM": '[true,null,"s",-12.5,{"k":1}]',
    }
    g = Gen(ext, consts)
    h = g.call_keep(f"@sa_json_parse({path(g,'DOC')})")
    g.show_i(h)
    g.call_show_i(f"@sa_json_kind({h})")
    g.out_call(f"@sa_json_value_count({h}, " + "{out})")
    g.out_str_call(f"@sa_json_object_key_at({h}, 0, " + "{op}, {ol})")
    g.out_str_call(f"@sa_json_object_key_at({h}, 99, " + "{op}, {ol})")
    g.out_str_call(f"@sa_json_object_get_string({h}, {path(g,'K_NAME')}, " + "{op}, {ol})")
    g.out_call(f"@sa_json_object_get_i64({h}, {path(g,'K_N')}, " + "{out})")
    g.out_call(f"@sa_json_object_get_f64({h}, {path(g,'K_F')}, " + "{out})", "f64", "f")
    g.out_call(f"@sa_json_object_get_bool({h}, {path(g,'K_B')}, " + "{out})", "u8")
    g.out_call(f"@sa_json_object_get_i64({h}, {path(g,'K_MISS')}, " + "{out})")
    g.out_call(f"@sa_json_object_get_i64({h}, {path(g,'K_NAME')}, " + "{out})")
    arr = g.out_call(f"@sa_json_object_get({h}, {path(g,'K_ARR')}, " + "{out})", show=None)
    g.live.append(arr)
    g.call_show_i(f"@sa_json_kind({arr})")
    g.out_call(f"@sa_json_value_count({arr}, " + "{out})")
    el = g.out_call(f"@sa_json_array_get({arr}, 1, " + "{out})", show=None)
    g.live.append(el)
    g.call_show_i(f"@sa_json_kind({el})")
    sp = g.call_keep(f"@sa_json_string_ptr({el})")
    sl = g.call_keep(f"@sa_json_string_len({el})")
    g.emit(f"call @show_s({sp}, {sl})")
    g.out_call(f"@sa_json_array_get({arr}, 9, " + "{out})")
    g.out_call(f"@sa_json_as_i64({arr}, " + "{out})")
    # mutations
    g.call_show_i(f"@sa_json_object_set_string({h}, {path(g,'K_NEW')}, {path(g,'V_HELLO')})")
    g.call_show_i(f"@sa_json_object_set_i64({h}, {path(g,'K_N')}, 100)")
    g.call_show_i(f"@sa_json_object_set_f64({h}, {path(g,'K_F')}, 2.75)")
    g.call_show_i(f"@sa_json_object_set_bool({h}, {path(g,'K_B')}, 0)")
    g.call_show_i(f"@sa_json_object_set_node({h}, {path(g,'K_COPY')}, {arr})")
    g.call_show_i(f"@sa_json_object_remove({h}, {path(g,'K_MISS')})")
    g.call_show_i(f"@sa_json_array_push_string({arr}, {path(g,'V_WORD')})")
    g.call_show_i(f"@sa_json_array_push_i64({arr}, -5)")
    g.call_show_i(f"@sa_json_array_push_f64({arr}, 0.125)")
    g.call_show_i(f"@sa_json_array_push_bool({arr}, 1)")
    g.call_show_i(f"@sa_json_array_push_null({arr})")
    g.call_show_i(f"@sa_json_array_push_node({arr}, {el})")
    buf = g.out_call(f"@sa_json_stringify({h}, " + "{out})", show=None)
    g.live.append(buf)
    bp = g.call_keep(f"@sa_json_buffer_data({buf})")
    bl = g.call_keep(f"@sa_json_buffer_len({buf})")
    g.emit(f"call @show_s({bp}, {bl})")
    g.call_show_i(f"@sa_json_buffer_free({buf})")
    g.call_show_i(f"@sa_json_buffer_free({buf})")
    # non-finite stringify
    inf = g.v()
    g.emit(f"{inf} = fdiv 1.0, 0.0")
    g.call_show_i(f"@sa_json_object_set_f64({h}, {path(g,'K_INF')}, {inf})")
    g.emit(f"!{inf}")
    g.out_call(f"@sa_json_stringify({h}, " + "{out})")
    g.call_show_i(f"@sa_json_object_remove({h}, {path(g,'K_INF')})")
    # bad parse / bad handle
    g.call_show_i(f"@sa_json_parse({path(g,'BAD')})")
    g.call_show_i("@sa_json_kind(999)")
    g.call_show_i(f"@sa_json_free({el})")
    g.call_show_i(f"@sa_json_free({el})")
    # writer pretty + esc unicode
    w = g.out_call("@sa_json_writer_new(2, 0, 0, 1, 0, {out})", show=None)
    g.live.append(w)
    g.call_show_i(f"@sa_json_writer_begin_object({w})")
    g.call_show_i(f"@sa_json_writer_field_string({w}, {path(g,'K_NAME')}, {path(g,'V_HELLO')})")
    nm = g.out_call(f"@sa_json_object_get({h}, {path(g,'K_NAME')}, " + "{out})", show=None)
    g.live.append(nm)
    g.call_show_i(f"@sa_json_writer_field_node({w}, {path(g,'K_COPY')}, {nm})")
    g.call_show_i(f"@sa_json_writer_field_i64({w}, {path(g,'K_N')}, 7)")
    g.call_show_i(f"@sa_json_writer_field_f64({w}, {path(g,'K_F')}, 0.5)")
    g.call_show_i(f"@sa_json_writer_field_bool({w}, {path(g,'K_B')}, 1)")
    g.call_show_i(f"@sa_json_writer_field_null({w}, {path(g,'K_NEW')})")
    g.call_show_i(f"@sa_json_writer_field_node({w}, {path(g,'K_ARR')}, {arr})")
    g.call_show_i(f"@sa_json_writer_object_field({w}, {path(g,'K_OBJ')})")
    g.call_show_i(f"@sa_json_writer_begin_array({w})")
    g.call_show_i(f"@sa_json_writer_write_i64({w}, 1)")
    g.call_show_i(f"@sa_json_writer_write_string({w}, {path(g,'V_WORD')})")
    g.call_show_i(f"@sa_json_writer_write_bool({w}, 0)")
    g.call_show_i(f"@sa_json_writer_write_null({w})")
    g.call_show_i(f"@sa_json_writer_write_f64({w}, 3.0)")
    g.call_show_i(f"@sa_json_writer_write_node({w}, {arr})")
    g.call_show_i(f"@sa_json_writer_end_array({w})")
    g.call_show_i(f"@sa_json_writer_end_object({w})")
    g.call_show_i(f"@sa_json_writer_write_i64({w}, 9)")
    wb = g.out_call(f"@sa_json_writer_finish({w}, " + "{out})", show=None)
    g.live.append(wb)
    wp = g.call_keep(f"@sa_json_buffer_data({wb})")
    wl = g.call_keep(f"@sa_json_buffer_len({wb})")
    g.emit(f"call @show_s({wp}, {wl})")
    g.call_show_i(f"@sa_json_writer_finish_buffer({w})")
    g.call_show_i(f"@sa_json_writer_free({w})")
    # writer str_arr + nonportable
    w2 = g.out_call("@sa_json_writer_new(0, 0, 1, 0, 1, {out})", show=None)
    g.live.append(w2)
    g.call_show_i(f"@sa_json_writer_begin_array({w2})")
    g.call_show_i(f"@sa_json_writer_write_string({w2}, {path(g,'V_WORD')})")
    inf2 = g.v()
    g.emit(f"{inf2} = fdiv 1.0, 0.0")
    g.call_show_i(f"@sa_json_writer_write_f64({w2}, {inf2})")
    g.emit(f"!{inf2}")
    g.call_show_i(f"@sa_json_writer_end_array({w2})")
    wb2 = g.call_keep(f"@sa_json_writer_finish_buffer({w2})")
    wp2 = g.call_keep(f"@sa_json_buffer_data({wb2})")
    wl2 = g.call_keep(f"@sa_json_buffer_len({wb2})")
    g.emit(f"call @show_s({wp2}, {wl2})")
    # scanner
    sc = g.out_call("@sa_json_scanner_new({out})", show=None)
    g.live.append(sc)
    g.call_show_i(f"@sa_json_scanner_feed({sc}, {path(g,'FEED1')})")
    for _ in range(3):
        tok_next(g, sc)
    g.call_show_i(f"@sa_json_scanner_feed({sc}, {path(g,'FEED2')})")
    g.call_show_i(f"@sa_json_scanner_end_input({sc})")
    for _ in range(8):
        tok_next(g, sc)
    g.call_show_i(f"@sa_json_scanner_free({sc})")
    # stream
    st = g.call_keep(f"@sa_json_stream_new({path(g,'STREAM')})")
    g.show_i(st)
    for _ in range(10):
        g.call_show_i(f"@sa_json_stream_next({st})")
        p2 = g.call_keep(f"@sa_json_stream_get_slice_ptr({st})")
        l2 = g.call_keep(f"@sa_json_stream_get_slice_len({st})")
        g.emit(f"call @show_s({p2}, {l2})")
    g.call_show_i(f"@sa_json_stream_free({st})")
    g.call_show_i(f"@sa_json_free({arr})")
    g.call_show_i(f"@sa_json_free({h})")
    return g.render()

def tok_next(g, sc):
    tok = g.v()
    g.emit(f"{tok} = stack_alloc 24")
    g.emit(f"store {tok}+0, 0 as i64")
    g.emit(f"store {tok}+8, 0 as i64")
    g.emit(f"store {tok}+16, 0 as i64")
    g.call_show_i(f"@sa_json_scanner_next({sc}, {tok})")
    kind = g.v()
    g.emit(f"{kind} = load {tok}+0 as u32")
    g.emit(f"call @show_i({kind})")
    g.emit(f"!{kind}")
    pv = g.v(); lv = g.v()
    g.emit(f"{pv} = load {tok}+8 as ptr")
    g.emit(f"{lv} = load {tok}+16 as u64")
    g.emit(f"call @show_s({pv}, {lv})")
    g.emit(f"!{pv}")
    g.emit(f"!{lv}")
    g.emit(f"!{tok}")


# ---------------- toml ----------------
def toml_sample():
    ext = [
        ("sa_toml_parse", "&p: ptr, len: u64", "u64"),
        ("sa_toml_new", "", "u64"),
        ("sa_toml_free", "h: u64", "i64"),
        ("sa_toml_last_error", "op: ptr, ol: ptr", "i64"),
        ("sa_toml_kind", "h: u64, &p: ptr, plen: u64, out: ptr", "i64"),
        ("sa_toml_get_string", "h: u64, &p: ptr, plen: u64, op: ptr, ol: ptr", "i64"),
        ("sa_toml_get_datetime", "h: u64, &p: ptr, plen: u64, op: ptr, ol: ptr", "i64"),
        ("sa_toml_get_i64", "h: u64, &p: ptr, plen: u64, out: ptr", "i64"),
        ("sa_toml_get_f64", "h: u64, &p: ptr, plen: u64, out: ptr", "i64"),
        ("sa_toml_get_bool", "h: u64, &p: ptr, plen: u64, out: ptr", "i64"),
        ("sa_toml_array_len", "h: u64, &p: ptr, plen: u64, out: ptr", "i64"),
        ("sa_toml_table_len", "h: u64, &p: ptr, plen: u64, out: ptr", "i64"),
        ("sa_toml_array_get_string", "h: u64, &p: ptr, plen: u64, idx: i64, op: ptr, ol: ptr", "i64"),
        ("sa_toml_array_get_i64", "h: u64, &p: ptr, plen: u64, idx: i64, out: ptr", "i64"),
        ("sa_toml_table_key_at", "h: u64, &p: ptr, plen: u64, idx: i64, op: ptr, ol: ptr", "i64"),
        ("sa_toml_set_string", "h: u64, &p: ptr, plen: u64, &d: ptr, dlen: u64", "i64"),
        ("sa_toml_set_datetime", "h: u64, &p: ptr, plen: u64, &d: ptr, dlen: u64", "i64"),
        ("sa_toml_array_push_string", "h: u64, &p: ptr, plen: u64, &d: ptr, dlen: u64", "i64"),
        ("sa_toml_array_push_datetime", "h: u64, &p: ptr, plen: u64, &d: ptr, dlen: u64", "i64"),
        ("sa_toml_set_i64", "h: u64, &p: ptr, plen: u64, v: i64", "i64"),
        ("sa_toml_set_f64", "h: u64, &p: ptr, plen: u64, v: f64", "i64"),
        ("sa_toml_set_bool", "h: u64, &p: ptr, plen: u64, v: i64", "i64"),
        ("sa_toml_array_push_i64", "h: u64, &p: ptr, plen: u64, v: i64", "i64"),
        ("sa_toml_array_push_f64", "h: u64, &p: ptr, plen: u64, v: f64", "i64"),
        ("sa_toml_array_push_bool", "h: u64, &p: ptr, plen: u64, v: i64", "i64"),
        ("sa_toml_set_table", "h: u64, &p: ptr, plen: u64", "i64"),
        ("sa_toml_array_push_table", "h: u64, &p: ptr, plen: u64", "i64"),
        ("sa_toml_remove", "h: u64, &p: ptr, plen: u64", "i64"),
        ("sa_toml_stringify", "h: u64, op: ptr, ol: ptr", "i64"),
    ]
    doc = (
        '# comment\n'
        'title = "bear \\"T\\"\\n"\n'
        'count = 1_000\n'
        'hexv = 0xFF\n'
        'octv = 0o17\n'
        'binv = 0b101\n'
        'ratio = 3.25\n'
        'expv = 1e3\n'
        'flag = true\n'
        'when = 1979-05-27T07:32:00Z\n'
        'day = 1979-05-27\n'
        'clock = 07:32:00.5\n'
        'spaced = 1979-05-27 07:32:00\n'
        'tags = ["a", "b",\n  "c",]\n'
        'nums = [1, 2, 3]\n'
        'point = {x = 1, y = 2}\n'
        "lit = 'C:\\path'\n"
        'multi = """\nline1\nline2"""\n'
        'a.b.c = 9\n'
        '"quoted key" = 5\n'
        '[owner]\n'
        'name = "tom"\n'
        'age = 42\n'
        '[owner.addr]\n'
        'city = "x"\n'
        '[[items]]\n'
        'name = "first"\n'
        'qty = 1\n'
        '[[items]]\n'
        'name = "second"\n'
        'qty = 2\n'
    )
    consts = {
        "DOC": doc,
        "BAD": "x = 1\nx = 2\n",
        "BAD2": "x = 01\n",
        "BAD3": "[t]\ny = 1\n[t]\nz = 2\n",
        "P_EMPTY": "", "P_TITLE": "title", "P_COUNT": "count",
        "P_HEX": "hexv", "P_RATIO": "ratio", "P_FLAG": "flag",
        "P_WHEN": "when", "P_DAY": "day", "P_TAGS": "tags",
        "P_NUMS": "nums", "P_POINT": "point", "P_POINT_X": "point.x",
        "P_OWNER": "owner", "P_OWNER_NAME": "owner.name",
        "P_ABC": "a.b.c", "P_QK": '"quoted key"',
        "P_ITEMS": "items", "P_ITEM0": "items.0.name",
        "P_MISS": "missing", "P_MULTI": "multi", "P_LIT": "lit",
        "P_SPACED": "spaced", "P_CLOCK": "clock",
        "P_NEW_DEEP": "new.deep.value", "P_NEWARR": "newarr",
        "P_ITEM2_NAME": "items.2.name", "P_WHEN2": "when2",
        "P_RATIO2": "ratio2", "P_FLAG2": "flag2",
        "V_WORD": "word", "V_DT": "2020-01-02T03:04:05Z",
    }
    g = Gen(ext, consts)
    h = g.call_keep(f"@sa_toml_parse({path(g,'DOC')})")
    g.show_i(h)
    for p in ["P_EMPTY","P_TITLE","P_COUNT","P_RATIO","P_FLAG","P_WHEN",
              "P_TAGS","P_POINT","P_OWNER","P_MISS"]:
        g.out_call(f"@sa_toml_kind({h}, {path(g,p)}, " + "{out})", "u32")
    g.out_str_call(f"@sa_toml_get_string({h}, {path(g,'P_TITLE')}, " + "{op}, {ol})")
    g.out_str_call(f"@sa_toml_get_string({h}, {path(g,'P_MULTI')}, " + "{op}, {ol})")
    g.out_str_call(f"@sa_toml_get_string({h}, {path(g,'P_LIT')}, " + "{op}, {ol})")
    g.out_str_call(f"@sa_toml_get_datetime({h}, {path(g,'P_WHEN')}, " + "{op}, {ol})")
    g.out_str_call(f"@sa_toml_get_datetime({h}, {path(g,'P_SPACED')}, " + "{op}, {ol})")
    g.out_str_call(f"@sa_toml_get_datetime({h}, {path(g,'P_CLOCK')}, " + "{op}, {ol})")
    g.out_call(f"@sa_toml_get_i64({h}, {path(g,'P_COUNT')}, " + "{out})")
    g.out_call(f"@sa_toml_get_i64({h}, {path(g,'P_HEX')}, " + "{out})")
    g.out_call(f"@sa_toml_get_i64({h}, {path(g,'P_ABC')}, " + "{out})")
    g.out_call(f"@sa_toml_get_i64({h}, {path(g,'P_QK')}, " + "{out})")
    g.out_call(f"@sa_toml_get_i64({h}, {path(g,'P_POINT_X')}, " + "{out})")
    g.out_call(f"@sa_toml_get_f64({h}, {path(g,'P_RATIO')}, " + "{out})", "f64", "f")
    g.out_call(f"@sa_toml_get_bool({h}, {path(g,'P_FLAG')}, " + "{out})", "u32")
    g.out_call(f"@sa_toml_get_i64({h}, {path(g,'P_TITLE')}, " + "{out})")
    g.out_call(f"@sa_toml_array_len({h}, {path(g,'P_TAGS')}, " + "{out})")
    g.out_call(f"@sa_toml_table_len({h}, {path(g,'P_EMPTY')}, " + "{out})")
    g.out_call(f"@sa_toml_table_len({h}, {path(g,'P_OWNER')}, " + "{out})")
    g.out_str_call(f"@sa_toml_array_get_string({h}, {path(g,'P_TAGS')}, 1, " + "{op}, {ol})")
    g.out_call(f"@sa_toml_array_get_i64({h}, {path(g,'P_NUMS')}, 2, " + "{out})")
    g.out_call(f"@sa_toml_array_get_i64({h}, {path(g,'P_NUMS')}, 9, " + "{out})")
    g.out_str_call(f"@sa_toml_table_key_at({h}, {path(g,'P_OWNER')}, 0, " + "{op}, {ol})")
    g.out_str_call(f"@sa_toml_table_key_at({h}, {path(g,'P_EMPTY')}, 0, " + "{op}, {ol})")
    g.out_str_call(f"@sa_toml_get_string({h}, {path(g,'P_ITEM0')}, " + "{op}, {ol})")
    g.out_call(f"@sa_toml_array_len({h}, {path(g,'P_ITEMS')}, " + "{out})")
    # writes
    g.call_show_i(f"@sa_toml_set_string({h}, {path(g,'P_NEW_DEEP')}, {path(g,'V_WORD')})")
    g.call_show_i(f"@sa_toml_set_i64({h}, {path(g,'P_COUNT')}, 7)")
    g.call_show_i(f"@sa_toml_set_f64({h}, {path(g,'P_RATIO2')}, 0.5)")
    g.call_show_i(f"@sa_toml_set_bool({h}, {path(g,'P_FLAG2')}, 0)")
    g.call_show_i(f"@sa_toml_set_datetime({h}, {path(g,'P_WHEN2')}, {path(g,'V_DT')})")
    g.call_show_i(f"@sa_toml_array_push_string({h}, {path(g,'P_TAGS')}, {path(g,'V_WORD')})")
    g.call_show_i(f"@sa_toml_array_push_i64({h}, {path(g,'P_NUMS')}, 4)")
    g.call_show_i(f"@sa_toml_array_push_f64({h}, {path(g,'P_NEWARR')}, 1.25)")
    g.call_show_i(f"@sa_toml_array_push_bool({h}, {path(g,'P_NEWARR')}, 1)")
    g.call_show_i(f"@sa_toml_array_push_datetime({h}, {path(g,'P_NEWARR')}, {path(g,'V_DT')})")
    g.call_show_i(f"@sa_toml_array_push_string({h}, {path(g,'P_TITLE')}, {path(g,'V_WORD')})")
    g.call_show_i(f"@sa_toml_set_table({h}, {path(g,'P_OWNER')})")
    g.call_show_i(f"@sa_toml_array_push_table({h}, {path(g,'P_ITEMS')})")
    g.call_show_i(f"@sa_toml_set_string({h}, {path(g,'P_ITEM2_NAME')}, {path(g,'V_WORD')})")
    g.call_show_i(f"@sa_toml_remove({h}, {path(g,'P_FLAG2')})")
    g.call_show_i(f"@sa_toml_remove({h}, {path(g,'P_MISS')})")
    g.call_show_i(f"@sa_toml_remove({h}, {path(g,'P_NUMS')})")
    g.out_str_call(f"@sa_toml_stringify({h}, " + "{op}, {ol})")
    # errors
    for bad in ["BAD", "BAD2", "BAD3"]:
        g.call_show_i(f"@sa_toml_parse({path(g,bad)})")
        g.out_str_call("@sa_toml_last_error({op}, {ol})")
    # new doc
    h2 = g.call_keep("@sa_toml_new()")
    g.show_i(h2)
    g.call_show_i(f"@sa_toml_set_string({h2}, {path(g,'P_TITLE')}, {path(g,'V_WORD')})")
    g.out_str_call(f"@sa_toml_stringify({h2}, " + "{op}, {ol})")
    g.out_str_call("@sa_toml_last_error({op}, {ol})")
    g.call_show_i(f"@sa_toml_free({h2})")
    g.call_show_i(f"@sa_toml_free({h2})")
    g.call_show_i(f"@sa_toml_free({h})")
    return g.render()


# ---------------- yaml ----------------
def yaml_sample():
    ext = [
        ("sa_yaml_parse", "&p: ptr, len: u64", "u64"),
        ("sa_yaml_parse_at", "&p: ptr, len: u64, idx: i64", "u64"),
        ("sa_yaml_count_documents", "&p: ptr, len: u64, out: ptr", "i64"),
        ("sa_yaml_free", "h: u64", "i64"),
        ("sa_yaml_last_error", "op: ptr, ol: ptr", "i64"),
        ("sa_yaml_kind", "h: u64, &p: ptr, plen: u64, out: ptr", "i64"),
        ("sa_yaml_get_string", "h: u64, &p: ptr, plen: u64, op: ptr, ol: ptr", "i64"),
        ("sa_yaml_get_i64", "h: u64, &p: ptr, plen: u64, out: ptr", "i64"),
        ("sa_yaml_get_f64", "h: u64, &p: ptr, plen: u64, out: ptr", "i64"),
        ("sa_yaml_get_bool", "h: u64, &p: ptr, plen: u64, out: ptr", "i64"),
        ("sa_yaml_array_len", "h: u64, &p: ptr, plen: u64, out: ptr", "i64"),
        ("sa_yaml_table_len", "h: u64, &p: ptr, plen: u64, out: ptr", "i64"),
        ("sa_yaml_array_get_string", "h: u64, &p: ptr, plen: u64, idx: i64, op: ptr, ol: ptr", "i64"),
        ("sa_yaml_table_key_at", "h: u64, &p: ptr, plen: u64, idx: i64, op: ptr, ol: ptr", "i64"),
        ("sa_yaml_array_get_i64", "h: u64, &p: ptr, plen: u64, idx: i64, out: ptr", "i64"),
        ("sa_yaml_new", "", "u64"),
        ("sa_yaml_set_string", "h: u64, &p: ptr, plen: u64, &d: ptr, dlen: u64", "i64"),
        ("sa_yaml_array_push_string", "h: u64, &p: ptr, plen: u64, &d: ptr, dlen: u64", "i64"),
        ("sa_yaml_set_i64", "h: u64, &p: ptr, plen: u64, v: i64", "i64"),
        ("sa_yaml_set_f64", "h: u64, &p: ptr, plen: u64, v: f64", "i64"),
        ("sa_yaml_set_bool", "h: u64, &p: ptr, plen: u64, v: i64", "i64"),
        ("sa_yaml_array_push_i64", "h: u64, &p: ptr, plen: u64, v: i64", "i64"),
        ("sa_yaml_array_push_f64", "h: u64, &p: ptr, plen: u64, v: f64", "i64"),
        ("sa_yaml_array_push_bool", "h: u64, &p: ptr, plen: u64, v: i64", "i64"),
        ("sa_yaml_set_null", "h: u64, &p: ptr, plen: u64", "i64"),
        ("sa_yaml_set_table", "h: u64, &p: ptr, plen: u64", "i64"),
        ("sa_yaml_array_push_null", "h: u64, &p: ptr, plen: u64", "i64"),
        ("sa_yaml_array_push_table", "h: u64, &p: ptr, plen: u64", "i64"),
        ("sa_yaml_remove", "h: u64, &p: ptr, plen: u64", "i64"),
        ("sa_yaml_stringify", "h: u64, op: ptr, ol: ptr", "i64"),
        ("sa_yaml_to_json", "h: u64, op: ptr, ol: ptr", "i64"),
    ]
    doc = (
        'title: bear yaml\n'
        'count: 42\n'
        'hexv: 0x1F\n'
        'octv: 0o17\n'
        'oldoct: 017\n'
        'ratio: 2.5\n'
        'expv: 1.0e3\n'
        'flag: true\n'
        'off: False\n'
        'nothing: ~\n'
        'quoted: "a\\tb\\u00e9"\n'
        "single: 'it''s'\n"
        'plain: hello world # comment\n'
        'tags:\n'
        '  - alpha\n'
        '  - beta\n'
        'nums: [1, 2, 3]\n'
        'flow: {x: 1, y: [true, null]}\n'
        'owner:\n'
        '  name: tom\n'
        '  addr:\n'
        '    city: x\n'
        'literal: |\n'
        '  line1\n'
        '  line2\n'
        'folded: >\n'
        '  word one\n'
        '  word two\n'
        '\n'
        '  next para\n'
        'strip: |-\n'
        '  no nl\n'
        'base: &base\n'
        '  a: 1\n'
        '  b: 2\n'
        'derived:\n'
        '  <<: *base\n'
        '  b: 20\n'
        '  c: 3\n'
        'alias: *base\n'
        'items:\n'
        '  - name: first\n'
        '    qty: 1\n'
        '  - name: second\n'
        '    qty: 2\n'
        'seqmap:\n'
        '- one\n'
        '- two\n'
    )
    multi = "---\na: 1\n---\nb: two\n...\n"
    consts = {
        "DOC": doc, "MULTI": multi,
        "BAD": "a: 1\na: 2\n",
        "BAD2": "a: [1,\n",
        "BAD3": "a: *nope\n",
        "SCALAR": "just some text\n",
        "SEQ": "- 10\n- 20\n",
        "INF": "v: .inf\n",
        "P_EMPTY": "", "P_TITLE": "title", "P_COUNT": "count",
        "P_HEX": "hexv", "P_OCT": "octv", "P_OLDOCT": "oldoct",
        "P_RATIO": "ratio", "P_FLAG": "flag", "P_OFF": "off",
        "P_NOTHING": "nothing", "P_QUOTED": "quoted",
        "P_SINGLE": "single", "P_PLAIN": "plain", "P_TAGS": "tags",
        "P_NUMS": "nums", "P_FLOW": "flow", "P_FLOW_X": "flow.x",
        "P_OWNER": "owner", "P_CITY": "owner.addr.city",
        "P_LITERAL": "literal", "P_FOLDED": "folded",
        "P_STRIP": "strip", "P_DERIVED": "derived",
        "P_DERIVED_A": "derived.a", "P_DERIVED_B": "derived.b",
        "P_ITEMS": "items", "P_ITEM0": "items.0.name",
        "P_SEQMAP": "seqmap", "P_MISS": "missing",
        "P_A": "a", "P_B": "b", "P_V": "v",
        "P_NEW_DEEP": "new.deep.value", "P_NEWARR": "newarr",
        "P_NEWNULL": "newnull", "P_NEWTAB": "newtab",
        "P_NEWTAB_X": "newtab.x", "V_WORD": "word",
        "V_TRICKY": "true", "V_COLON": "a: b",
    }
    g = Gen(ext, consts)
    h = g.call_keep(f"@sa_yaml_parse({path(g,'DOC')})")
    g.show_i(h)
    for p in ["P_EMPTY","P_TITLE","P_COUNT","P_RATIO","P_FLAG",
              "P_NOTHING","P_TAGS","P_OWNER","P_MISS"]:
        g.out_call(f"@sa_yaml_kind({h}, {path(g,p)}, " + "{out})", "u32")
    for p in ["P_TITLE","P_QUOTED","P_SINGLE","P_PLAIN","P_CITY",
              "P_LITERAL","P_FOLDED","P_STRIP","P_ITEM0"]:
        g.out_str_call(f"@sa_yaml_get_string({h}, {path(g,p)}, " + "{op}, {ol})")
    for p in ["P_COUNT","P_HEX","P_OCT","P_OLDOCT","P_FLOW_X",
              "P_DERIVED_A","P_DERIVED_B"]:
        g.out_call(f"@sa_yaml_get_i64({h}, {path(g,p)}, " + "{out})")
    g.out_call(f"@sa_yaml_get_f64({h}, {path(g,'P_RATIO')}, " + "{out})", "f64", "f")
    g.out_call(f"@sa_yaml_get_bool({h}, {path(g,'P_FLAG')}, " + "{out})", "u32")
    g.out_call(f"@sa_yaml_get_bool({h}, {path(g,'P_OFF')}, " + "{out})", "u32")
    g.out_call(f"@sa_yaml_array_len({h}, {path(g,'P_TAGS')}, " + "{out})")
    g.out_call(f"@sa_yaml_array_len({h}, {path(g,'P_SEQMAP')}, " + "{out})")
    g.out_call(f"@sa_yaml_table_len({h}, {path(g,'P_EMPTY')}, " + "{out})")
    g.out_call(f"@sa_yaml_table_len({h}, {path(g,'P_DERIVED')}, " + "{out})")
    g.out_str_call(f"@sa_yaml_array_get_string({h}, {path(g,'P_TAGS')}, 1, " + "{op}, {ol})")
    g.out_call(f"@sa_yaml_array_get_i64({h}, {path(g,'P_NUMS')}, 2, " + "{out})")
    g.out_str_call(f"@sa_yaml_table_key_at({h}, {path(g,'P_OWNER')}, 0, " + "{op}, {ol})")
    g.out_str_call(f"@sa_yaml_stringify({h}, " + "{op}, {ol})")
    g.out_str_call(f"@sa_yaml_to_json({h}, " + "{op}, {ol})")
    # writes
    g.call_show_i(f"@sa_yaml_set_string({h}, {path(g,'P_NEW_DEEP')}, {path(g,'V_TRICKY')})")
    g.call_show_i(f"@sa_yaml_set_string({h}, {path(g,'P_TITLE')}, {path(g,'V_COLON')})")
    g.call_show_i(f"@sa_yaml_set_i64({h}, {path(g,'P_COUNT')}, 7)")
    g.call_show_i(f"@sa_yaml_set_f64({h}, {path(g,'P_RATIO')}, 0.5)")
    g.call_show_i(f"@sa_yaml_set_bool({h}, {path(g,'P_FLAG')}, 0)")
    g.call_show_i(f"@sa_yaml_set_null({h}, {path(g,'P_NEWNULL')})")
    g.call_show_i(f"@sa_yaml_set_table({h}, {path(g,'P_NEWTAB')})")
    g.call_show_i(f"@sa_yaml_set_i64({h}, {path(g,'P_NEWTAB_X')}, 3)")
    g.call_show_i(f"@sa_yaml_array_push_string({h}, {path(g,'P_TAGS')}, {path(g,'V_WORD')})")
    g.call_show_i(f"@sa_yaml_array_push_i64({h}, {path(g,'P_NUMS')}, 4)")
    g.call_show_i(f"@sa_yaml_array_push_f64({h}, {path(g,'P_NEWARR')}, 1.25)")
    g.call_show_i(f"@sa_yaml_array_push_bool({h}, {path(g,'P_NEWARR')}, 1)")
    g.call_show_i(f"@sa_yaml_array_push_null({h}, {path(g,'P_NEWARR')})")
    g.call_show_i(f"@sa_yaml_array_push_table({h}, {path(g,'P_ITEMS')})")
    g.call_show_i(f"@sa_yaml_remove({h}, {path(g,'P_NEWNULL')})")
    g.call_show_i(f"@sa_yaml_remove({h}, {path(g,'P_MISS')})")
    g.call_show_i(f"@sa_yaml_remove({h}, {path(g,'P_TAGS')})")
    g.out_str_call(f"@sa_yaml_stringify({h}, " + "{op}, {ol})")
    # multi-doc
    g.out_call(f"@sa_yaml_count_documents({path(g,'MULTI')}, " + "{out})")
    h1 = g.call_keep(f"@sa_yaml_parse_at({path(g,'MULTI')}, 1)")
    g.show_i(h1)
    g.out_str_call(f"@sa_yaml_get_string({h1}, {path(g,'P_B')}, " + "{op}, {ol})")
    g.call_show_i(f"@sa_yaml_parse_at({path(g,'MULTI')}, 5)")
    g.out_str_call("@sa_yaml_last_error({op}, {ol})")
    # scalar / seq roots
    hs = g.call_keep(f"@sa_yaml_parse({path(g,'SCALAR')})")
    g.show_i(hs)
    g.out_call(f"@sa_yaml_kind({hs}, {path(g,'P_EMPTY')}, " + "{out})", "u32")
    g.out_str_call(f"@sa_yaml_stringify({hs}, " + "{op}, {ol})")
    hq = g.call_keep(f"@sa_yaml_parse({path(g,'SEQ')})")
    g.show_i(hq)
    g.out_call(f"@sa_yaml_array_len({hq}, {path(g,'P_EMPTY')}, " + "{out})")
    g.out_str_call(f"@sa_yaml_to_json({hq}, " + "{op}, {ol})")
    # inf to_json error
    hi = g.call_keep(f"@sa_yaml_parse({path(g,'INF')})")
    g.show_i(hi)
    g.out_str_call(f"@sa_yaml_stringify({hi}, " + "{op}, {ol})")
    g.out_str_call(f"@sa_yaml_to_json({hi}, " + "{op}, {ol})")
    g.out_str_call("@sa_yaml_last_error({op}, {ol})")
    # errors
    for bad in ["BAD", "BAD2", "BAD3"]:
        g.call_show_i(f"@sa_yaml_parse({path(g,bad)})")
        g.out_str_call("@sa_yaml_last_error({op}, {ol})")
    # new
    h2 = g.call_keep("@sa_yaml_new()")
    g.show_i(h2)
    g.call_show_i(f"@sa_yaml_set_string({h2}, {path(g,'P_TITLE')}, {path(g,'V_WORD')})")
    g.out_str_call(f"@sa_yaml_stringify({h2}, " + "{op}, {ol})")
    g.call_show_i(f"@sa_yaml_free({h2})")
    g.call_show_i(f"@sa_yaml_free({h2})")
    g.call_show_i(f"@sa_yaml_free({h})")
    return g.render()


# ---------------- regex ----------------
def regex_sample():
    ext = [
        ("sa_regex_compile", "&p: ptr, plen: u64, cflags: i64", "u64"),
        ("sa_regex_match", "h: u64, &t: ptr, tlen: u64, start: i64, eflags: i64", "u64"),
        ("sa_regex_group_ptr", "m: u64, idx: i64", "ptr"),
        ("sa_regex_group_len", "m: u64, idx: i64", "u64"),
        ("sa_regex_group_start", "m: u64, idx: i64", "i64"),
        ("sa_regex_group_count", "m: u64", "i64"),
        ("sa_regex_free", "h: u64", "i64"),
        ("sa_regex_match_free", "m: u64", "i64"),
        ("sa_regex_match_all", "h: u64, &t: ptr, tlen: u64, eflags: i64", "u64"),
        ("sa_regex_match_list_count", "l: u64", "i64"),
        ("sa_regex_match_list_at", "l: u64, idx: i64", "u64"),
        ("sa_regex_match_list_free", "l: u64", "i64"),
        ("sa_regex_replace", "h: u64, &t: ptr, tlen: u64, &r: ptr, rlen: u64, eflags: i64", "u64"),
        ("sa_regex_replace_all", "h: u64, &t: ptr, tlen: u64, &r: ptr, rlen: u64, eflags: i64", "u64"),
        ("sa_regex_buffer_data", "h: u64", "ptr"),
        ("sa_regex_buffer_len", "h: u64", "u64"),
        ("sa_regex_buffer_free", "h: u64", "i64"),
        ("sa_regex_split", "h: u64, &t: ptr, tlen: u64, limit: i64", "u64"),
        ("sa_regex_split_count", "s: u64", "i64"),
        ("sa_regex_split_ptr", "s: u64, idx: i64", "ptr"),
        ("sa_regex_split_len", "s: u64, idx: i64", "u64"),
        ("sa_regex_split_free", "s: u64", "i64"),
    ]
    consts = {
        "P1": "^([a-z]+)-([0-9]+)$", "T1": "bear-42",
        "P2": "[0-9]+", "T2": "a12 b345 c6",
        "P3": "([a-z]+)@([a-z]+)", "T3": "user@host and a@b",
        "R3": "$2/$1 $$ $&",
        "P4": "[,;]+", "T4": "a,b;;c,d",
        "P5": "(,)", "T5": "a,b,c",
        "P6": "\\(ab\\)\\+c", "T6": "xababc",
        "P7": "BEAR", "T7": "xx bear yy",
        "P8": "[[:upper:]][[:lower:]]+", "T8": "xx Hello World",
        "P9": "([ab])\\1", "T9": "xybbz",
        "P10": "\\bcat\\b", "T10": "concat cat scatter",
        "P11": "a{2,3}", "T11": "baaaac",
        "P12": "(", "P13": "zzz", "T13": "abc",
        "P14": "\\w+\\s\\S+", "T14": "hi there",
        "P15": "[^0-9]+", "T15": "12ab34",
        "P16": "colou?r|gray", "T16": "color gray colour",
        "P17": "^b", "T17": "a\nb",
        "P18": "a.c", "T18": "a\nc",
    }
    g = Gen(ext, consts)
    def group(g, m, idx):
        p = g.call_keep(f"@sa_regex_group_ptr({m}, {idx})")
        l = g.call_keep(f"@sa_regex_group_len({m}, {idx})")
        g.emit(f"call @show_s({p}, {l})")
        g.call_show_i(f"@sa_regex_group_start({m}, {idx})")
    # ERE groups
    h = g.call_keep(f"@sa_regex_compile({path(g,'P1')}, 1)")
    g.show_i(h)
    m = g.call_keep(f"@sa_regex_match({h}, {path(g,'T1')}, 0, 0)")
    g.show_i(m)
    g.call_show_i(f"@sa_regex_group_count({m})")
    for i in range(4):
        group(g, m, i)
    g.call_show_i(f"@sa_regex_match_free({m})")
    # match_all
    h2 = g.call_keep(f"@sa_regex_compile({path(g,'P2')}, 1)")
    lst = g.call_keep(f"@sa_regex_match_all({h2}, {path(g,'T2')}, 0)")
    g.show_i(lst)
    g.call_show_i(f"@sa_regex_match_list_count({lst})")
    for i in range(4):
        mm = g.call_keep(f"@sa_regex_match_list_at({lst}, {i})")
        g.show_i(mm)
        group(g, mm, 0)
    g.call_show_i(f"@sa_regex_match_list_free({lst})")
    # replace / replace_all
    h3 = g.call_keep(f"@sa_regex_compile({path(g,'P3')}, 1)")
    for fn in ["sa_regex_replace", "sa_regex_replace_all"]:
        buf = g.call_keep(f"@{fn}({h3}, {path(g,'T3')}, {path(g,'R3')}, 0)")
        g.show_i(buf)
        bp = g.call_keep(f"@sa_regex_buffer_data({buf})")
        bl = g.call_keep(f"@sa_regex_buffer_len({buf})")
        g.emit(f"call @show_s({bp}, {bl})")
        g.call_show_i(f"@sa_regex_buffer_free({buf})")
    # split plain + limit + captures
    h4 = g.call_keep(f"@sa_regex_compile({path(g,'P4')}, 1)")
    for lim in [0, 2]:
        sp = g.call_keep(f"@sa_regex_split({h4}, {path(g,'T4')}, {lim})")
        g.show_i(sp)
        g.call_show_i(f"@sa_regex_split_count({sp})")
        for i in range(5):
            pp = g.call_keep(f"@sa_regex_split_ptr({sp}, {i})")
            ll = g.call_keep(f"@sa_regex_split_len({sp}, {i})")
            g.emit(f"call @show_s({pp}, {ll})")
        g.call_show_i(f"@sa_regex_split_free({sp})")
    h5 = g.call_keep(f"@sa_regex_compile({path(g,'P5')}, 1)")
    sp5 = g.call_keep(f"@sa_regex_split({h5}, {path(g,'T5')}, 0)")
    g.call_show_i(f"@sa_regex_split_count({sp5})")
    for i in range(5):
        pp = g.call_keep(f"@sa_regex_split_ptr({sp5}, {i})")
        ll = g.call_keep(f"@sa_regex_split_len({sp5}, {i})")
        g.emit(f"call @show_s({pp}, {ll})")
    # BRE, icase, posix, backref, wb, interval, classes, alt
    cases = [("P6","T6",0), ("P7","T7",3), ("P8","T8",1),
             ("P9","T9",1), ("P10","T10",1), ("P11","T11",1),
             ("P14","T14",1), ("P15","T15",1), ("P16","T16",1),
             ("P17","T17",5), ("P17","T17",1), ("P18","T18",1),
             ("P18","T18",5)]
    for p, t, cf in cases:
        hh = g.call_keep(f"@sa_regex_compile({path(g,p)}, {cf})")
        mm = g.call_keep(f"@sa_regex_match({hh}, {path(g,t)}, 0, 0)")
        g.show_i(mm)
        group(g, mm, 0)
        group(g, mm, 1)
        g.call_show_i(f"@sa_regex_match_free({mm})")
        g.call_show_i(f"@sa_regex_free({hh})")
    # invalid / nomatch / bad handle
    g.call_show_i(f"@sa_regex_compile({path(g,'P12')}, 1)")
    h13 = g.call_keep(f"@sa_regex_compile({path(g,'P13')}, 1)")
    g.call_show_i(f"@sa_regex_match({h13}, {path(g,'T13')}, 0, 0)")
    g.call_show_i(f"@sa_regex_match(999, {path(g,'T13')}, 0, 0)")
    g.call_show_i("@sa_regex_free(999)")
    g.call_show_i(f"@sa_regex_free({h13})")
    g.call_show_i(f"@sa_regex_free({h13})")
    g.call_show_i(f"@sa_regex_free({h})")
    g.call_show_i(f"@sa_regex_free({h2})")
    g.call_show_i(f"@sa_regex_free({h3})")
    return g.render()

if __name__ == "__main__":
    (S / "json.sa").write_text(json_sample())
    (S / "toml.sa").write_text(toml_sample())
    (S / "yaml.sa").write_text(yaml_sample())
    (S / "regex.sa").write_text(regex_sample())
    print("json/toml/yaml/regex written")
