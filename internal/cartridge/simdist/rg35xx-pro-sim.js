// node_modules/@solidjs/signals/dist/prod/core/error.js
var e = class extends Error {
	constructor(e) {
		let t = Error, n = t.stackTraceLimit;
		n && (t.stackTraceLimit = 0), super(), n && (t.stackTraceLimit = n), this.source = e;
	}
}, t = class extends Error {
	constructor(e, t) {
		try {
			var n = String(t instanceof Error ? t.message : t);
		} catch {}
		super(n, { cause: t }), this.source = e;
	}
};
function n(e) {
	return e instanceof t ? e.cause : e;
}
// node_modules/@solidjs/signals/dist/prod/core/constants.js
var r = 1024, i = 2048, a = 4096, o = 8192, s = 16384, c = 1 << 17, l = 1 << 18, u = 1 << 19, d = 1 << 22, f = 1 << 23, p = 1 << 20, m = 1024, h = 1 << 21, g = 1 << 22, _ = {}, v = {}, y = Symbol("refresh"), b = Set;
// node_modules/@solidjs/signals/dist/prod/core/owner.js
function ee(e) {
	let t = e.pe;
	for (; t;) t.R |= 32, ee(t), t = t.Ge;
}
var x;
function S(e) {
	try {
		e();
	} catch (e) {
		x || (x = [e]), B();
	}
}
function te(e) {
	let t = x;
	if (x = void 0, t && !e) throw t[0];
}
function ne(e) {
	let t = e.Me, n = e.Ge;
	t === null ? e._parent.pe = n : t.Ge = n, n !== null && (n.Me = t), e.Me = null;
}
function C(e, t = !1, n) {
	let r = e.R;
	if (r & 64) return;
	t && (n || e.T === null || e.T.me === null && e.T.Le === null || C(e, !1, !0), e.R = r | 64, e.X && (gi(e), e.m & 1 && e.T?.Re != null || r & 2048 || V.length) && B());
	let i = n ? e.T.me : e.pe;
	for (n ? e.T.me = null : e.pe = null; i;) i.l &= -33, gr(i, R), si(i), i.Me = i, C(i, !0), i = i.Ge;
	if (n || (e.be = 0), t && !n && !(r & 32) && e._parent !== null && !(e._parent.R & 64) && ne(e), T(e, n), t && e.ze) {
		let t = e.ze;
		e.ze = void 0, S(t);
	}
}
function w(e, t) {
	let n = e.pe;
	t.Me = null, t.Ge = n, n !== null && (n.Me = t), e.pe = t;
}
function T(e, t) {
	let n = t ? e.T.Le : e.ke;
	if (n) {
		if (t ? e.T.Le = null : e.ke = null, Array.isArray(n)) for (let e = n.length - 1; e >= 0; e--) S(n[e]);
		else S(n);
	}
}
function re(e, t) {
	for (; e.l & 4 && e._parent;) e = e._parent;
	if (e.id != null) return function(e, t) {
		let n = t.toString(36), r = n.length - 1;
		return e + (r ? String.fromCharCode(64 + r) : "") + n;
	}(e.id, t ? e.be++ : e.be);
	throw Error();
}
function ie(e, t, n) {
	return e?.id ?? (t ? n?.id : n?.id == null ? void 0 : function(e) {
		return re(e, !0);
	}(n));
}
function E() {
	return W;
}
function D(e, t = W) {
	return t && (t.ke ? Array.isArray(t.ke) ? t.ke.push(e) : t.ke = [t.ke, e] : t.ke = e), e;
}
function O(e = !0) {
	e && function(e) {
		let t = e.Ke, n = t?.R & 4 && !(e.R & 64) && G(t);
		if (n) return ne(e), e.R |= 32, e._parent = t, ee(e), e.Ge = n.me, n.me = e;
	}(this) || (C(this, e), x && !H.Y && te());
}
function ae(e) {
	let t = W, n = e?.transparent ?? !1, r = {
		id: ie(e, n, t),
		l: n ? 4 : 0,
		R: 0,
		Qe: !0,
		Ke: io(t),
		pe: null,
		Ge: null,
		Me: null,
		ke: null,
		A: t?.A || v,
		be: 0,
		T: null,
		_parent: t,
		dispose: O
	};
	return t && w(t, r), r;
}
// \0@oxc-project+runtime@0.163.0/helpers/esm/typeof.js
function k(e) {
	"@babel/helpers - typeof";
	return k = typeof Symbol == "function" && typeof Symbol.iterator == "symbol" ? function(e) {
		return typeof e;
	} : function(e) {
		return e && typeof Symbol == "function" && e.constructor === Symbol && e !== Symbol.prototype ? "symbol" : typeof e;
	}, k(e);
}
// \0@oxc-project+runtime@0.163.0/helpers/esm/toPrimitive.js
function oe(e, t) {
	if (k(e) != "object" || !e) return e;
	var n;
	if (typeof Symbol < "u" && (n = e[Symbol.toPrimitive]) !== void 0) {
		var r = n.call(e, t || "default");
		if (k(r) != "object") return r;
		throw TypeError("@@toPrimitive must return a primitive value.");
	}
	return (t === "string" ? String : Number)(e);
}
// \0@oxc-project+runtime@0.163.0/helpers/esm/defineProperty.js
function A(e, t, n) {
	return (t = function(e) {
		var t = oe(e, "string");
		return k(t) == "symbol" ? t : t + "";
	}(t)) in e ? Object.defineProperty(e, t, {
		value: n,
		enumerable: !0,
		configurable: !0,
		writable: !0
	}) : e[t] = n, e;
}
var se = null, ce = null, le = null, ue = null, de = null, fe = null, pe = null, me = null, he = null, ge = null, _e = null, et = null, tt = null, nt = null, rt = null, it = null, at = null, ot = null, st = null, ct = null, lt = void 0, j = [];
function ut(e, t = null) {
	let n = {
		ln: [],
		rn: [[], []],
		fn: [],
		eo: null,
		_parent: t,
		P: e,
		Pe: null,
		tt: 0,
		nt: !1,
		nn: null,
		Ue: !1,
		un: !1,
		I: null
	};
	return e || j.push(n), n;
}
var M = null, N = null, P = null;
function dt(e, t) {
	if (H.Y && !t || N !== null) return L(e);
	P === null ? P = I(e) : pt(I(e), P), B();
}
function F(e) {
	return e.T.Re = I(e.T.Re);
}
function ft(e) {
	return e = I(e), j.indexOf(e) === -1 ? null : e;
}
function I(e) {
	for (; e.eo !== null;) e = e.eo;
	return e;
}
function L(e) {
	let t = e && ft(e), n = N;
	n === null ? (e === null || t) && (N = t || ut(!1)) : t && pt(t, n), H.Y || B();
}
function pt(e, t) {
	var n, r, i;
	e = I(e), t = I(t), e === t || e.P || t.P || (e.eo = t, t.tt += e.tt, (n = t).nt || (n.nt = e.nt), (r = t).ns || (r.ns = e.ns), er(t.ln, e.ln), er(t.rn[0], e.rn[0]), er(t.rn[1], e.rn[1]), er(t.fn, e.fn), e.I !== null && er((i = t).I ?? (i.I = []), e.I), j.splice(j.indexOf(e), 1));
}
function mt(e) {
	return e.tt !== 0 || gt(e.ln, e) || !!de?.(e);
}
var ht = null;
function gt(e, t, n) {
	for (let r = 0; r < e.length; r++) {
		let i = e[r];
		if (!(!(i.m & 1) || i.R & 64 || i.l & 8192 || i.T.Re !== null && F(i) !== t || n && !n(i, t))) {
			if (i.i === 1) {
				if (_t(i, ht ?? t)) return !0;
			} else for (let e = i.o; e !== null; e = e.t) {
				let n = e.u;
				if ((n.i === 1 && n.m & 1 || n.R & 2048 || n.l & 16384 && n.m === 1) && (e.Ne === n.de || n.T?.U != null) && !(n.R & 64) && _t(n, ht ?? t)) return !0;
			}
		}
	}
	return !1;
}
function _t(e, t) {
	return !ge?.(e) && !(e.R & 32 && function(e, t) {
		for (; e?.R & 32;) e = e._parent;
		return e?.l & 256 && e.T?.Re != null && F(e) === I(t);
	}(e, t));
}
var en = [], tn = [];
function nn(e, t) {
	e.l |= 256, function(e, t) {
		let n = G(e);
		n.Re !== t && (n.Re = t, t.ln.push(e));
	}(e, t);
}
function rn(e, t) {
	for (let n = e.pe; n !== null; n = n.Ge) n.T?.Re?.P || (n.X !== void 0 && (n.l & 256 || nn(n, t), n.l |= p), rn(n, t));
}
var R = {
	et: Array(2e3).fill(void 0),
	p: !1,
	Fe: 0,
	Et: 0
}, z = 0, an = !1, on = !1, sn = !1, cn = 0, ln = 0, un = 0;
function B() {
	on ? sn || (sn = !0, console.error(fn)) : an || (an = !0, !cn && !H.Y && queueMicrotask(lr));
}
var dn = Symbol.for("solid-js/root-error-hook"), fn = "[REACTIVITY_HALTED]";
function pn(e) {
	if (on) return;
	on = !0, te(!0);
	let t = fn, n = e !== void 0 && globalThis.reportError;
	n || e === void 0 ? console.error(t) : console.error(t, e), n && n(e);
}
var mn = class e {
	constructor() {
		A(this, "rn", [[], []]), A(this, "Y", !1);
	}
	flush() {
		if (!this.Y) {
			this.Y = !0, ts(), P = M = null;
			try {
				fi(), ti(R, e._e), this.settle(), z++, an = R.Et >= R.Fe || V.length !== 0, this.run(1), this.run(2);
			} finally {
				this.Y = !1, P = null;
			}
		}
	}
	settle() {
		le?.() && ti(R, e._e);
		let t = N;
		N = null, ce?.(t);
		let n = t !== null && !t.P ? I(t) : null;
		if (n !== null) {
			let e = V.length;
			for (let t = 0; t < e; t++) {
				let e = V[t];
				if (!(e.l & 2304) && (e.T === null || e.T.Re === null || !e.T.Re.P)) {
					if (e.ue === _ && e.m & 4 && e.i !== 1) continue;
					if (e.ue !== _ && !(e.m & 5) && e.T?.me == null && e.T?.Le == null && !e.T?.Te && os(e, e.le, e.ue)) {
						e.T && (e.T.Ve = !1), e.ue = _, e.l &= -129;
						continue;
					}
					nn(e, n);
				}
				e.l & 128 && rn(e, n);
			}
			V.length = 0, tt?.(n), tn.splice(0);
		} else {
			cr();
			for (let e = 0; e < en.length; e++) {
				let t = en[e];
				t.T?.U == null && !t.Ae && oi(t);
			}
		}
		en.length && (en.length = 0);
		let r = this.rn;
		this.rn = [[], []];
		for (let e = j.length - 1; e >= 0; e--) {
			let t = j[e];
			mt(t) || (N && I(N) === t && (N = null), j.splice(e, 1), ue?.(t), gn(t), e = j.length);
		}
		nt?.();
		let i = n && ft(n);
		rt?.(i);
		let a = i !== null;
		for (let e = 0; e < 2; e++) a && er(i.rn[e], r[e]), this.rn[e] = a || this.rn[e].length ? [].concat(a ? [] : r[e], this.rn[e]) : r[e];
		if (tn.length !== 0) {
			let e = tn.splice(0).sort((e, t) => e.he - t.he);
			for (let t = 0; t < e.length; t++) e[t].R & 64 || ga(e[t]);
		}
		_e?.();
	}
	run(e) {
		let t = this.rn[e - 1];
		t.length && (this.rn[e - 1] = [], ur(t, e));
	}
	enqueue(e, t, n = M) {
		e && (n?.P ? n : this).rn[e - 1].push(t), B();
	}
	notify(e, t, n, r) {
		return me?.(e, n & t, r) ? !0 : t & 1 ? (n & 1 && M === null && L(null), !0) : !1;
	}
};
function hn(e) {
	let t;
	for (let n = 0; n < e.fn.length; n++) {
		let r = e.fn[n], a = r.T?.U?.source;
		if (!(r.R & 64 || r.m & 2 && (r.i || !(r.l & 8388608)) && a !== r && (a?.m ?? 2) & 2) && r.R & 2048) {
			t = 1, e.P || (r.R &= ~i), r.Ae = !1;
			for (let e = r.pe; e !== null; e = e.Ge) e.i && (e.Ae = !1);
			fe?.(r), fr(r);
		}
	}
	return e.fn.length = 0, t;
}
function gn(e) {
	let t = hn(e);
	for (let t = 0; t < e.ln.length; t++) {
		let n = e.ln[t];
		n.T.Re !== null && F(n) === e && (n.T.Re = null, sr(n));
	}
	t ? H.rn[1].push(() => _n(e)) : _n(e);
}
function _n(e) {
	for (let t = 0; t < 2; t++) er(H.rn[t], e.rn[t]), e.rn[t] = [];
}
function er(e, t) {
	for (let n = 0; n < t.length; n++) e.push(t[n]);
}
var V = [];
function tr(e) {
	V.push(e), H.Y || (_o = !0);
}
var nr = 0;
function rr() {
	nr++;
}
function ir(e) {
	e.we = nr;
	let t = !!(e.l & 512) && e.T?.De !== void 0;
	for (let n = e.o; n !== null; n = n.t) {
		let r = n.u;
		r.R & 4 && n.Ne === r.de && (n !== r._ || !e.X) && (r.R |= a), t && r.l & 8 ? r.R |= 256 : (fr(r), r.R & 8388608 && ei(r._parent, 1));
	}
}
function ar(e) {
	e.Ae = !0, H.enqueue(e.i, e);
}
function or(e) {
	return e.ue !== _ && (e.le = e.ue, e.ue = _);
}
function sr(e) {
	var t;
	if (!e.X) {
		e.l &= -385, or(e);
		return;
	}
	let n = !!(e.m & 1) && (e.ue === _ || !((t = e).m & 4) && !!t.T?.Ee && !t.T.Ve && (t.ue = _, !0)), i = e.l & h;
	if (!n && e.T && (e.T.Te = null), e.l = n ? e.l & -1048833 | m : e.l & -3147137, i) {
		let t = e.ue;
		e.ue = _, e.ie = z + 1, pa(e, 2, t);
	} else or(e) && (e.m &= -5, e.T != null && (e.T.je = _), e.i && e.i !== 3 && ar(e));
	e.Ie = !1, !n && e.T && (e.T.Ve = !1), e.R &= ~r, e.T?.U ?? oi(e), e.m & 1 || (e.m &= -5), !n && e.T && (e.T.me !== null || e.T.Le !== null) && ls(e, () => C(e, !1, !0));
}
function cr() {
	for (let e = 0; e < V.length; e++) {
		let t = V[e];
		t.l & 2304 || sr(t);
	}
	V.length = 0;
}
var H = new mn();
function lr(e) {
	if (ln > 0) return e ? e() : void 0;
	if (e) {
		cn++;
		try {
			return e();
		} finally {
			try {
				lr();
			} finally {
				cn--;
			}
		}
	}
	if (!H.Y && !on) {
		for (; an;) H.flush();
		te();
	}
}
function ur(e, t) {
	for (let n of e) dr(n, t);
}
function dr(e, t) {
	typeof e == "function" ? e(t) : mn.q(e, t);
}
// node_modules/@solidjs/signals/dist/prod/core/heap.js
function fr(e) {
	R.Fe > e.he && (R.Fe = e.he), mr(e, R);
}
function pr(e, t) {
	let n = io(e._parent)?.he ?? -1;
	n >= e.he && (e.he = n + 1);
	let r = e.he, i = t.et[r];
	if (i === void 0) t.et[r] = e;
	else {
		let t = i.We;
		t.ve = e, e.We = t, i.We = e;
	}
	r > t.Et && (t.Et = r);
}
function mr(e, t) {
	let n = e.R;
	n & 12 || (n & 1 ? e.R = n & -4 | 10 : (e.R = n | 8, t.p && ei(e)), n & 16 || pr(e, t));
}
function hr(e, t) {
	let n = e.R;
	n & 28 || (e.R = n | 16, pr(e, t));
}
function gr(e, t) {
	let n = e.R;
	if (!(n & 24)) return;
	e.R = n & -25;
	let r = e.he;
	if (e.We === e) t.et[r] = void 0;
	else {
		let n = e.ve, i = t.et[r], a = n ?? i;
		e === i ? t.et[r] = n : e.We.ve = n, a.We = e.We;
	}
	e.We = e, e.ve = void 0;
}
function _r(e) {
	if (!e.p) {
		e.p = !0;
		for (let t = 0; t <= e.Et; t++) for (let n = e.et[t]; n !== void 0; n = n.ve) n.R & 8 && ei(n);
	}
}
function ei(e, t = 2) {
	let n = e.R;
	if (!((n & 3) >= t)) {
		e.R = n & -4 | t;
		for (let t = e.o; t !== null; t = t.t) ei(t.u, 1);
	}
}
function ti(e, t) {
	for (e.p = !1, e.Fe = 0; e.Fe <= e.Et; e.Fe++) {
		let n = e.et[e.Fe];
		for (; n !== void 0;) n.R & 8 ? t(n) : ni(n, e), n = e.et[e.Fe];
	}
	e.Et = 0;
}
function ni(e, t) {
	gr(e, t);
	let n = e.he;
	for (let t = e.C; t; t = t.G) {
		let r = t.S;
		r.X && t.Ne === e.de && r.he >= n && (n = r.he + 1);
	}
	if (e.he !== n) {
		e.he = n, ri(e, n);
		for (let n = e.o; n !== null; n = n.t) n.u !== e._parent && hr(n.u, t);
	}
}
function ri(e, t) {
	for (let n = e.pe; n; n = n.Ge) if (n.Qe) ri(n, t);
	else if (n.he <= t) {
		let e = n.R & 24;
		gr(n, R), n.he = t + 1, e && (e & 8 ? mr : hr)(n, R), ri(n, t + 1);
	}
}
// node_modules/@solidjs/signals/dist/prod/core/graph.js
var ii;
function ai(e) {
	let t = e.S, n = e.G, r = e.t, i = e.en;
	return r === null ? t.Ze = i : r.en = i, i === null ? (t.o = r, r === null && (t.l & 4096 ? ii(t) : t.T?.Ye && S(t.T.Ye), t.X && t.l & 32 && !(t.R & 32) && !(t.m & 1) && (ci ? ci.push(t) : ui(t)))) : i.t = r, n;
}
function oi(e) {
	let t = e._, n = t === null ? e.C : t.G;
	if (n !== null) {
		do
			n = ai(n);
		while (n !== null);
		t === null ? e.C = null : t.G = null;
	}
}
function si(e) {
	e.C && (e._ = null, oi(e));
}
var ci = null, li = (e) => ci = e;
function ui(e) {
	gr(e, R), si(e), C(e, !0);
}
var di = new b();
function fi() {
	if (di.size !== 0) {
		for (let e of di) !e.o && e.l & 32 && !(e.m & 1) && !(e.R & 96) && ui(e);
		di.clear();
	}
}
function pi(e, t) {
	let n = t._;
	if (n !== null && n.S === e) return;
	let r = null, i = t.R & 4;
	if (i && (r = n === null ? t.C : n.G) !== null && r.S === e) return r.Ne = t.de, t._ = r;
	let a = e.Ze;
	if (a !== null && a.u === t && (!i || a.Ne === t.de)) return;
	let o = t._ = e.Ze = {
		S: e,
		u: t,
		G: r,
		en: a,
		t: null,
		Ne: t.de
	};
	n === null ? t.C = o : n.G = o, a === null ? e.o = o : a.t = o, rr();
}
// node_modules/@solidjs/signals/dist/prod/core/async.js
function mi(e, t) {
	var n;
	return !e.T?.se?.has(t) && (((n = G(e)).se ?? (n.se = new b())).add(t), !0);
}
function hi(e, t) {
	let n = e.T?.se;
	return n?.delete(t) ? (n.size || (e.T.se = void 0), !0) : !1;
}
function gi(e) {
	e.T !== null && (e.T.Ee = null);
}
function _i(e) {
	e.T !== null && (e.T.se = void 0);
}
function ea(e, t) {
	for (let n = e.C; n; n = n.G) {
		let e = n.S;
		if (!(e.R & 64) && (e === t ? e.m & 1 : e.T?.se?.has(t))) return !0;
	}
	return !1;
}
function ta(e, t) {
	G(e).fe = !0, t.source && mi(e, t.source), e.m & 2 || na(e, t.source, t);
}
function na(t, n, r) {
	if (!n) {
		t.T !== null && (t.T.U = null);
		return;
	}
	let i = r instanceof e && r.source === n ? r : t.T?.U;
	G(t).U = i instanceof e && i.source === n ? i : new e(n);
}
function ra(e, t) {
	for (let n = e.o; n !== null; n = n.t) t(n.u, n);
}
function ia(e, t) {
	let n = new b(), r = (e) => {
		let i = n.has(e);
		t(e, i) !== !1 && !i && (n.add(e), ra(e, r));
	};
	ra(e, r);
}
function aa(e) {
	e.X && e.l & 32 && !e.o && !(e.R & 32) && !(e.m & 1) && (e.R & 8 ? e.R |= d : ui(e));
}
function oa(e) {
	let t;
	if (ia(e, (e, n) => {
		!n && !e.o && e.l & 32 && (t ?? (t = [])).push(e);
	}), t) for (let e of t) aa(e);
}
function sa(e, n, r) {
	return !(e.l & 256 || r && e.R & 16384 && H.Y && !e.rr) || M ? !1 : (_i(e), e.T && (e.T.fe = !1), (e.m &= 6) & 2 || na(e), e.ue = n instanceof t ? n : new t(e, n), e.l |= 128 | h, ca(e), B(), !0);
}
function ca(e, t = e) {
	hi(e, t);
	let n = !1, r;
	if (ia(e, (i, a) => {
		if (a || t !== e && ea(i, t) || !hi(i, t)) return !1;
		i.ie = z;
		let o = i.T?.se?.values().next().value, s = i.m & 2;
		o ? s || na(i, o) : (i.m &= -2, s || na(i), i.l & 256 && !(t.m & 1) && L(F(i)), i.T?.fe && (fr(i), n = !0), i.T !== null && (i.T.fe = !1), !i.o && i.l & 32 && (r ?? (r = [])).push(i), ot?.(i, e));
	}), r) for (let e of r) aa(e);
	n && B();
}
function la(e) {
	return typeof e == "object" && !!e && typeof e.then == "function";
}
function ua(t, n, r, i) {
	let a = !1, o = !1;
	if (typeof n == "object" && n && po(() => {
		a = n[Symbol.asyncIterator], o = !a && la(n);
	}), !o && !a) return t.T !== null && (t.T.Ee = null), t.Ie = !1, n;
	G(t).Ee = n, t.T.ce = un || 0x7fffffff, t.T.se = void 0;
	let s, c = (r) => {
		if (t.T?.Ee !== n) return;
		let a = r instanceof e;
		a && t.Ie ? (gi(t), ta(t, r), t.ie = z) : ((a || !sa(t, r)) && (pa(t, a ? 1 : 2, r), a || C(t, !1, !0)), a && ca(t), t.ie = z, a || oa(t), i?.(r, a));
	}, l = (e, i) => {
		if (t.T?.Ee !== n || t.R & 2) return;
		let a = at && V.some((e) => e.ue !== _), o = t.m & 4;
		if (fa(t), r) {
			if (!r(e, o, c)) return;
		} else ss(t, () => e);
		t.ue === _ && (t.Ie = !1, oi(t)), ca(t), B(), (i || !a) && lr(), i?.();
	}, u = () => t.l & 32 && !t.o && !(t.m & 1) ? (ui(t), !0) : !1, d = (e, r) => {
		let i = e[Symbol.asyncIterator](), a = !1, o = !1, d = !r, f = () => {
			if (!o) {
				o = !0;
				try {
					let e = i.return?.();
					la(e) && e.then(void 0, () => {});
				} catch {}
			}
		};
		D(f, r), G(t).Se = f;
		let p = () => {
			try {
				u() || m();
			} catch (e) {
				c(e);
			}
		}, m = () => {
			let e, r, f = !1, h = !1, g = !0, _ = i.next();
			if ((la(_) ? _ : { then: (e) => void e(_) }).then((r) => {
				g && d ? (e = r, f = !0, r.done && (o = !0)) : t.T?.Ee !== n || (r.done ? (o = !0, a ? (B(), lr()) : l(void 0), u()) : (a = !0, l(r.value, p)));
			}, (e) => {
				g && d ? (r = e, h = !0) : t.T?.Ee === n && (o = !0, c(e), u());
			}), g = !1, h) {
				if (o = !0, c(r), d) throw r;
				return !0;
			}
			return f && !e.done ? (s = e.value, a = !0, m()) : f && e.done;
		}, h = m();
		return d = !1, a || h;
	}, f = null, p = (e, t) => {
		let n = !1;
		if (typeof e == "object" && e && po(() => {
			n = e[Symbol.asyncIterator];
		}), !n) return !1;
		s = void 0;
		let r = d(e, t);
		return t || (f = r), !0;
	};
	if (o) {
		let e = !1, r = !1, i, a = !0;
		if (n.then((r) => {
			if (a) s = r, e = !0;
			else {
				try {
					if (t.T?.Ee === n && !(t.R & 64) && p(r, t)) return;
					l(r);
				} catch (e) {
					c(e);
				}
				u();
			}
		}, (e) => {
			a ? (i = e, r = !0) : (c(e), u());
		}), a = !1, r) throw c(i), i;
		e ? p(s) || (t.Ie = !1) : f = !1;
	}
	if (a && p(n), f !== null) {
		if (!f) {
			if (t.Ie) return t.le;
			throw new e(W);
		}
		t.Ie = !1;
	}
	return s;
}
function da(e, t = !1) {
	e.T?.se && _i(e), e.T?.fe && (e.T.fe = !1), e.m = t ? 0 : e.m & 4, e.T?.U && na(e);
	let n = so(e);
	n && n.call(e);
}
function fa(e, t = !1) {
	let n = e.T?.se;
	n && (n.delete(e), n.size) ? (e.T.fe = !1, t && (e.m = 1), na(e, n.values().next().value)) : da(e, t);
}
function pa(n, r, i) {
	r === 2 && !(i instanceof t) && !(i instanceof e) && (i = new t(n, i));
	let a = r === 1 && i instanceof e && i.source;
	a ? (n.m & 2 && (n.T.Te = n.T.U), mi(n, a)) : _i(n), n.m = r | (r === 2 ? n.m & 12 ? 8 : 0 : r === 1 && n.m & 8 ? 4 : n.m & 4), a ? na(n, a, i) : G(n).U = i;
	let o = so(n);
	o ? o.call(n) : ma(n, r, i);
}
function ma(t, n, r) {
	let i = n === 1 && r instanceof e && r.source;
	ra(t, (e, a) => {
		e.ie = z, e.l & 16384 || n === 1 && a.Ne !== e.de ? (n !== 1 && hi(e, t) && ca(e, t), fr(e), B()) : i && e.T?.se?.has(i) ? M === null && (e.l & 2304) == 256 && H.Y && !he?.(e, i.ie === z) && L(F(e)) : (i || n !== 1 && (e.T?.U !== r || e.T?.se)) && (tr(e), n === 1 && (e.l & 2304) == 256 && !e.i && L(F(e)), pa(e, n, r), e.rr?.st(n, r));
	});
}
// node_modules/@solidjs/signals/dist/prod/core/core.js
mn._e = (e) => {
	e.i === 3 ? (gr(e, R), e.Ae = !0, H.enqueue(2, e.Z)) : e.R & 32 && !(e.R & 65536) ? function(e) {
		gr(e, R), e.R &= -4, tn.push(e);
	}(e) : ga(e);
};
var U = !1, W = null, ha;
function ga(t, n = !1) {
	rr();
	let r = t.i, f, p = M, m = se && (ha = n && (p || ha)), g = t.l & h;
	if (!n) {
		if (gr(t, R), t.T !== null && (t.T.Ee = null, function(e) {
			let t = e.T?.Se;
			t != null && (e.T.Se = null, t());
		}(t)), t.l & 256) {
			let e = F(t);
			e.P || t.l & 524288 || (t.l & 8421376 ? e !== N && !(t.m & 4 || t.l & 1048576) && (t.ue !== _ && ir(t), t.ue = _, t.l &= -257) : dt(e, he?.(t, t.m & 4)));
		}
		if (r === 3 || t.l & 128) {
			let e = ci;
			li(f = []), C(t), li(e);
		} else (t.pe !== null || t.ke !== null) && function(e) {
			ee(e);
			let t = G(e);
			t.Le = e.ke, t.me = e.pe, e.ke = null, e.pe = null, e.be = 0;
		}(t);
		t.l & 2097152 && (t.ue = _, t.l ^= h);
	}
	let v = t.m & 12, y = t.m & 2 && t.T?.U, b = !!(t.m & 1) && t.T?.se, x = t.T?.se?.has(t), S = !1, te = !!(t.R & 8192) && !(t.T !== null && !t.T.Ve && (t.m & 1 || t.ue !== _ && !t.T.Ht && !(t.R & 1024))), ne = W;
	W = t, t._ = null, t.de++;
	let w = t.R & d;
	t.R & o, t.R = 4 | t.R & (32 | o), t.ie = z;
	let T = t.ue === _ ? t.le : t.ue, re = t.he, ie = !1, E = !1, D = U;
	U = !0;
	try {
		if (t.l & 64) T = t.X(T), t.T !== null && (t.T.Ee = null), t.Ie = !1;
		else {
			let e = t.T?.Ee, n = t.X(T), r = typeof n == "object" && !!n, i = t.T?.Ee !== e;
			T = i || !r ? n : ua(t, n), !i && !r && (t.T !== null && (t.T.Ee = null), t.Ie = !1);
		}
		t.m === 0 && t.T === null || da(t, n);
	} catch (n) {
		let r = n instanceof e;
		if (r && t.Ie) ta(t, n);
		else if ((r || !(S = sa(t, n, !0))) && (r && (G(t).fe = !0), pa(t, r ? 1 : 2, n), r && x && !t.T?.Ee && ca(t)), (r || S) && b) for (let e of b) e !== t && (e.R & 64 || !(t.T?.se?.has(e) && (e.m & 1 || ea(t, e)))) && ca(t, e);
	} finally {
		if (U = D, ie = (t.R & a) !== 0, E = !!(t.R & (m ? p || r || !(t.m & 1) ? 128 | s : 0 : 128)), t.R = t.R & (96 | i | s | c | l | u) | (n ? t.R & 256 : 0), W = ne, f) for (let e of f) aa(e);
		t.T !== null && (t.T.Ve = te && (!!(t.m & 1) || t.ue !== _));
	}
	if (t.R & 64) {
		si(t), gi(t);
		return;
	}
	let O = !!t.T?.U || S;
	if (!O) {
		let e = t.ue === _, i = e ? t.le : t.ue, a = N ?? P, o = e && v && !r || !!t.T?.Te || !!(y && a) || !!g || !os(t, i, T);
		if (r && o && !(t.R & 262144 && !t.Ae && Object.is(t.ge, T)) && e && (t.Ae = !t.T?.U, n || H.enqueue(r, t, null)), !O) {
			if (o) (n ? !(a !== null && (E || io(ne)?.R & 128)) : r && t.ue === _) ? t.le = T : (t.ue = T, te && (G(t).Ve = !0), y && (t.T.Te = y), n && (nn(t, a), t.m |= 4, he?.(t, !m && N))), t.o !== null && ir(t);
			else if (t.he != re) for (let e = t.o; e !== null; e = e.t) hr(e.u, R);
		}
		if (!o && !t.T?.U && (y && function(e, t) {
			let n = !1;
			ia(e, (e, r) => {
				!r && e.T?.U === t && (fr(e), n = !0);
			}), n && B();
		}(t, y), b)) for (let e of b) e !== t && ca(t, e);
		x && !(t.m & 5) && ca(t);
	}
	if (n && E && t.m & 1) {
		let e = N ?? P;
		e && !e.P && (r && he?.(t) === 2 || nn(t, e));
	}
	t.T?.U || t.ue !== _ || r && t.Ae || (n || r === 3 ? oi(t) : function(e) {
		en.push(e);
	}(t)), (t.ue !== _ || t.T !== null && (t.T.me !== null || t.T.Le !== null) || t.m & 5 && (!n || t.m & 1)) && (t.l |= 128, tr(t)), ie && (fr(t), B()), w && aa(t);
}
function _a(e) {
	if (!(e.R & 68)) {
		if (e.R & 1) for (let t = e.C; t; t = t.G) {
			let n = t.S;
			if (n.X && _a(n), e.R & 2) break;
		}
		(e.R & 2 || e.m & 1 && e.T?.U && e.ie < z && !e.T?.Ee) && ga(e), e.R &= 376 | r | i | s | c | l | u;
	}
}
function eo(e, t) {
	let n = t?.transparent ?? !1, r = typeof t == "object" && !!t && "loadingValue" in t, i = {
		id: ie(t, n, W),
		l: (n ? 4 : 0) | !!t?.ownedWrite | (!W || t?.lazy ? 32 : 0) | (t?.sync ? 64 : 0) | (t?.ae ? 2 : 0) | (t?.xe ?? 0),
		ye: t?.equals ?? uo,
		ke: null,
		A: W?.A ?? v,
		be: 0,
		X: e,
		le: r ? t.loadingValue : void 0,
		he: 0,
		ve: void 0,
		We: null,
		C: null,
		_: null,
		de: 0,
		o: null,
		Ze: null,
		_parent: W,
		Ge: null,
		Me: null,
		pe: null,
		R: t?.lazy ? 512 : 0,
		m: r ? 0 : 4,
		ie: z,
		ue: _,
		we: -1,
		Ie: r,
		T: null
	};
	return t?.unobserved && (G(i).Ye = t.unobserved), lo(i, t), i;
}
function G(e) {
	return e.T ?? (e.T = {
		Ee: null,
		Se: null,
		U: void 0,
		fe: void 0,
		se: void 0,
		Ye: void 0,
		De: void 0,
		me: null,
		Le: null,
		Re: null,
		Ve: !1,
		je: _,
		Be: -1,
		ce: 0,
		Ue: !1,
		I: 0,
		Te: null
	});
}
function to(e, t) {
	e.R |= 128, (t.m & 4 || e.i !== 1) && dt(F(t), !e.i && e.m & 4 || he?.(e));
}
function no(e, t) {
	let n = it && e.l & 32768, r = se && M !== null;
	if (!(n && ct(e, t)) && !((!r || e.m & 4 && t.m & 1) && !n && (!(e.l & 1 << 23) || t.l & 1024))) {
		let a = F(t);
		if (r && M.over && I(M.over) === a && !n) return !1;
		if (!(!r && a === N && !n || ro(e, a))) return function(e, t) {
			t.fn.push(e), e.R |= i;
		}(e, a), (r || n) && pe(e, t), !0;
	}
	return to(e, t), !1;
}
function ro(e, t) {
	return (e.m & 4 || e.l & 1048576) && e.l & 256 && F(e) === t;
}
function io(e) {
	return e !== null && e.Qe ? e.Ke : e;
}
function ao(e, t, n, r, i) {
	let a = i?.transparent ?? !1, o = {
		id: ie(i, a, W),
		l: r << 23 | (a ? 4 : 0) | !!i?.ownedWrite | (i?.sync ? 64 : 0) | (i?.xe ?? 0),
		ye: !1,
		ke: null,
		A: W?.A ?? v,
		be: 0,
		X: e,
		le: void 0,
		he: 0,
		ve: void 0,
		We: null,
		C: null,
		_: null,
		de: 0,
		o: null,
		Ze: null,
		_parent: W,
		Ge: null,
		Me: null,
		pe: null,
		R: 512,
		m: 4,
		ie: z,
		ue: _,
		we: -1,
		Ie: !1,
		Ae: !1,
		ge: void 0,
		qe: t,
		Je: n,
		ze: void 0,
		i: r,
		T: null
	};
	return i?.unobserved && (G(o).Ye = i.unobserved), lo(o, co), o;
}
var oo = null;
function so(e) {
	return e.i ? oo : null;
}
var co = { lazy: !0 };
function lo(e, t) {
	e.We = e;
	let n = io(W);
	W && w(W, e), n && (e.he = n.he + 1), lt?.(e), !t?.lazy && ga(e, !0);
}
function uo(e, t) {
	return e === t;
}
var fo = null;
function po(e, t) {
	let n = U;
	U = !1;
	try {
		return e();
	} finally {
		U = n;
	}
}
var mo = 0;
function ho(e) {
	let t = mo;
	mo = W;
	try {
		po(e);
	} finally {
		mo = t;
	}
}
function go(e, t) {
	if (e.R & 512) e.R &= -513, ga(e, !0);
	else if (e.R & 64 && e.l & 32) {
		let t = e._parent;
		if (t !== null) {
			if (t.R & 64) {
				e.l &= -33;
				return;
			}
			e.R & 32 || w(t, e);
		}
		ga(e, !0);
	}
}
var _o = !1, es = [];
function ts() {
	if (_o = !1, es.length !== 0) {
		for (let e of es) e.l &= ~g;
		es.length = 0;
	}
}
function ns(e) {
	let t = io(W);
	if (fo !== null) return fo(e, t);
	if (typeof e.X == "function" && go(e), !e.X && e.T?.De === void 0 && (!_o || e.ue === _) && !(e.l & 2048)) return t && (U && pi(e, t), e.l & 256 && !(t.l & 16) && no(t, e)) || !t || e.ue === _ || t.l & 16 || e.ue === e.le && Object.is(e.ue, e.le) ? e.le : (is(t), e.ue);
	let n = !1, r;
	if (t && (U && (r = pi(e, t), e.X && function(e, t) {
		e.he >= R.Fe || e.R & 1 ? (ei(t), _r(R), _a(e)) : t.l & 65536 && _a(e);
		let n = e.he;
		e._parent === t ? e.R |= f : n >= t.he && ri(t, t.he = n + 1);
	}(e, t)), e.l & 256 && !(e.l & 2048) && !(t.l & 16) && (e.m & 4 ? to(t, e) : n = no(t, e))), e.m & 1 && !n) {
		if (t) {
			if (!(t.l & 16 || mo !== 0 && !U) || e.m & 4) throw !U && e !== t && pi(e, t), e.T?.U;
		} else if (e.m & 4) throw e.T?.U;
	}
	if (e.X && e.m & 2) {
		if (r && e.ie < z && !(e.R & 32)) return ga(e), ns(e);
		throw !n && e.l & 2097152 && rs(e, t), e.T?.U;
	}
	(n || !t) && function(e) {
		if (e.T?.Te) throw e.T.Te;
	}(e);
	let i = rs(e, n ? null : t);
	return !t && typeof e.X == "function" && e.l & 32 && !(e.m & 1) && !e.o && (di.add(e), B()), i;
}
function rs(t, n) {
	if (t.ue !== _ && t.m & 4 && (!n || n.l & 16)) {
		if (mo !== 0) {
			let e = io(W);
			if (e && t.l & 256 && ro(e, F(t))) return t.ue;
		}
		throw new e(null);
	}
	let r = n && _o ? H.Y || t.ue === _ || t.l & 4194304 ? _ : t.l & 256 ? t.T.Be === z ? t.T.je : _ : t.le : _;
	if (r !== _) return function(e) {
		return e.R |= a, !0;
	}(n), r;
	if (function(e, t) {
		return !t || e.ue === _ || t.l & 16;
	}(t, n)) return t.le;
	if (is(n, t), t.l & 2097152) throw t.ue;
	return t.ue;
}
function is(e, t) {
	t?.m & 4 || (e.R |= s);
}
var as = null;
function os(t, n, r) {
	if (t.ye === uo) return n === r;
	try {
		return t.ye && t.ye(n, r);
	} catch (n) {
		if (!(n instanceof e)) return pa(t, 2, n), !0;
	}
}
function ss(e, t) {
	as !== null && as(e);
	let n = e.ue === _ ? e.le : e.ue;
	if (typeof t == "function" && (t = t(n)), e.l & 256 && L(F(e)), !(e.m & 4 || e.T?.Te || !os(e, n, t))) return t;
	let r = e.ue !== _;
	return r ? e.l & 256 && !H.Y && function(e) {
		let t = e.T;
		t.Be !== z && (t.je = e.ue, t.Be = z, _o = !0);
	}(e) : tr(e), e.ue = t, W !== null && function(e) {
		H.Y || e.l & 4194304 || (e.l |= g, es.push(e));
	}(e), e.X !== void 0 && (e.ie = z), r && e.we === nr || (ir(e), B()), t;
}
function cs(e, t) {
	let n = e.l & 256 && !(e.R & 1024) && F(e) !== N;
	if (n && typeof t == "function") {
		let n = t(e.le);
		t = () => n;
	}
	return e.m & 2 && (e.T.Te = e.T.U, pa(e, 0)), t = ss(e, t), e.l &= ~h, n ? (e.R = e.R & -2 | 2, mr(e, R), B()) : e.ue !== _ && (e.R |= r), t;
}
function ls(e, t, n) {
	let r = W, i = U;
	W = e, U = !1;
	try {
		return n === void 0 ? t() : t(n);
	} finally {
		W = r, U = i;
	}
}
// node_modules/@solidjs/signals/dist/prod/core/identities.js
var us = null;
// node_modules/@solidjs/signals/dist/prod/core/effect.js
function ds(e, t, n, r) {
	let i = ao(e, t, n, r?.user ? 2 : 1, r);
	ga(i, !0), r?.defer ? or(i) : i.ue === _ && (i.T?.Re?.P || i.i === 2 || r?.schedule ? H.enqueue(i.i, i, i.T?.Re) : ps(i, 0));
}
function fs(e, t, n) {
	if (!H.notify(e, 2, 2)) throw pn(t), t;
}
function ps(e, r) {
	if (!e.Ae || e.R & 64 || r && et?.(e) || r && st?.(e)) return;
	if (e.m & 2 && e.i === 2) {
		let t = n(e.T?.U);
		e.ge = e.le, e.Ae = !1;
		try {
			e.Je ? e.Je(t, () => {
				let t = e.ze;
				e.ze = void 0, t?.();
			}) : console.error(t);
		} catch (t) {
			fs(e, t);
		}
		return;
	}
	let i = e.T?.U == null, a = e.ze;
	e.ze = void 0;
	try {
		a?.();
		let t = e.qe(e.le, e.ge);
		e.ze = typeof t == "function" ? t : void 0;
	} catch (n) {
		G(e).U = new t(e, n), e.m |= 2, fs(e, n);
	} finally {
		e.ge = e.le, e.Ae = !1, i && oi(e);
	}
}
mn.q = ps, function(e) {
	oo = e;
}(function() {
	let e = this.m, t = this.T?.U;
	if (e & 2) {
		if (H.notify(this, 1, 0), this.i === 2) {
			this.m & 2 && ar(this);
			return;
		}
		fs(this, n(t));
	} else this.i === 2 ? e & 1 && this.Ae && !t?.source?.T?.Ve && (G(this).fe = !(this.Ae = !1)) : this.i === 1 && H.notify(this, 3, e, t);
});
// node_modules/@solidjs/signals/dist/prod/store/types.js
var ms = Symbol(0), hs = Symbol(0), gs = Symbol(0), _s = null;
function ec(e) {
	return Reflect.ownKeys(e).filter((t) => Object.prototype.propertyIsEnumerable.call(e, t));
}
// node_modules/@solidjs/signals/dist/prod/signals.js
function tc(e) {
	let t = ns.bind(null, e);
	return t[y] = e, t;
}
// node_modules/@solidjs/signals/dist/prod/flatten.js
function nc(e, t) {
	if (typeof e == "function" && !e.length) {
		if (t?.doNotUnwrap) return e;
		do
			e = e();
		while (typeof e == "function" && !e.length);
	}
	if (!t?.skipNonRendered || e != null && e !== !0 && e !== !1 && e !== "") {
		if (Array.isArray(e)) {
			let n = [];
			return rc(e, n, t) ? () => {
				let e = [];
				return rc(n, e, {
					...t,
					doNotUnwrap: !1
				}), e;
			} : n;
		}
		return e;
	}
}
function rc(t, n = [], r) {
	let i = null, a = !1;
	for (let o = 0; o < t.length; o++) try {
		let e = t[o];
		if (typeof e == "function" && !e.length) {
			if (r?.doNotUnwrap) {
				n.push(e), a = !0;
				continue;
			}
			do
				e = e();
			while (typeof e == "function" && !e.length);
		}
		Array.isArray(e) ? a = rc(e, n, r) || a : r?.skipNonRendered && (e == null || e === !0 || e === !1 || e === "") || n.push(e);
	} catch (t) {
		if (!(t instanceof e)) throw t;
		i = t;
	}
	if (i) throw i;
	return a;
}
var ic = Object.freeze({});
function ac(e, t) {
	return t === 3 ? (e = e()) || ic : e;
}
var oc = class {
	constructor(e, t, n) {
		A(this, "source", void 0), A(this, "kind", void 0), A(this, "hidden", void 0), A(this, "table", 0), A(this, "keys", void 0), A(this, "descs", void 0), this.source = e, this.kind = t, this.hidden = n;
	}
};
function sc(e, t) {
	let n = e.hidden;
	return typeof n == "function" ? n(t) : n.includes(t);
}
function cc(e) {
	return ac(e.source, e.kind);
}
function lc(e) {
	return e[hs];
}
function uc(e, t) {
	if (t === 0) return Object.keys(e);
	if (t === 2 || e[ms] === e) {
		let t = e[gs];
		return t?.p === e ? _s(t) : Reflect.ownKeys(e);
	}
	return Object.keys(e);
}
function dc(e, t) {
	if (t === 1) {
		if (e.kind === 4) return function(e, t, n) {
			let r = [];
			return dl(e, n === void 0 ? void 0 : [n], t, r, null), r;
		}(e.source, !1, e);
		let t = uc(cc(e), e.kind), n = [];
		for (let r = 0; r < t.length; r++) sc(e, t[r]) || n.push(t[r]);
		return n;
	}
	return uc(ac(e, t), t);
}
function fc(e, t, n) {
	return t === 1 ? sc(e, n) ? !1 : e.kind === 4 ? ul(e.source, n) : n in cc(e) : n in ac(e, t);
}
function pc(e, t, n) {
	return t === 1 ? sc(e, n) ? void 0 : e.kind === 4 ? function(e, t) {
		let n = ll(e, t);
		return n === cl ? void 0 : n;
	}(e.source, n) : cc(e)[n] : ac(e, t)[n];
}
function mc(e, t) {
	return t === 0 ? !0 : t === 1 ? e.kind === 0 || e.kind === 4 && hc(e.source) : !1;
}
function hc(e) {
	let t = e.sources, n = e.kinds;
	for (let e = 0; e < t.length; e++) if (!mc(t[e], n[e])) return !1;
	return !0;
}
function gc(e) {
	if (!(ms in e)) return !0;
	let t = lc(e);
	return t instanceof _c ? hc(t) : t !== void 0 && mc(t, 1);
}
var _c = class {
	constructor(e, t) {
		A(this, "sources", void 0), A(this, "kinds", void 0), A(this, "table", 0), A(this, "keys", void 0), A(this, "descs", void 0), this.sources = e, this.kinds = t;
	}
};
function el(e) {
	return e && ms in e ? e[hs] : void 0;
}
function tl(e) {
	if (!e || !(ms in e)) return;
	let t = lc(e);
	return t instanceof oc ? ol(t) : t === void 0 ? void 0 : nl(t);
}
function nl(e) {
	let t = e.table;
	if (typeof t != "object") {
		let n = e.sources, r = e.kinds;
		for (let t = 0; t < n.length; t++) if (!mc(n[t], r[t])) {
			e.table = null;
			return;
		}
		t = /* @__PURE__ */ new Map(), rl(t, e, void 0), e.table = t;
	}
	return t === null ? void 0 : t;
}
function rl(e, t, n) {
	let r = t.sources, i = t.kinds;
	for (let t = 0; t < r.length; t++) {
		let a = r[t];
		if (i[t] === 1) {
			if (a.kind === 4) {
				n === void 0 ? n = [a] : n.push(a), rl(e, a.source, n), n.pop();
				continue;
			}
			let t = a.source, r = Reflect.ownKeys(t);
			for (let i = 0; i < r.length; i++) {
				let o = r[i];
				!sc(a, o) && !il(n, o) && al(e, o, t);
			}
		} else {
			let t = Reflect.ownKeys(a);
			for (let r = 0; r < t.length; r++) {
				let i = t[r];
				il(n, i) || al(e, i, a);
			}
		}
	}
}
function il(e, t) {
	if (e !== void 0) {
		for (let n = e.length - 1; n >= 0; n--) if (sc(e[n], t)) return !0;
	}
	return !1;
}
function al(e, t, n) {
	e.has(t) && e.delete(t), e.set(t, n);
}
function ol(e) {
	let t = e.table;
	if (typeof t != "object") {
		let n = e.source;
		if (e.kind === 4) {
			if (!hc(n)) {
				e.table = null;
				return;
			}
			t = /* @__PURE__ */ new Map(), rl(t, n, [e]);
		} else if (e.kind === 0) {
			t = /* @__PURE__ */ new Map();
			let r = Reflect.ownKeys(n);
			for (let i = 0; i < r.length; i++) {
				let a = r[i];
				sc(e, a) || t.set(a, n);
			}
		} else {
			e.table = null;
			return;
		}
		e.table = t;
	}
	return t === null ? void 0 : t;
}
function sl(e) {
	let t = e.table;
	return typeof t == "object" && t ? t : void 0;
}
var cl = Symbol();
function ll(e, t) {
	let n = sl(e);
	if (n !== void 0) {
		let e = n.get(t);
		return e === void 0 ? cl : e[t];
	}
	let r = e.sources, i = e.kinds;
	for (let e = r.length - 1; e >= 0; e--) {
		let n = i[e];
		if (n === 0) {
			let n = r[e];
			if (t in n) return n[t];
		} else if (n === 1) {
			let n = r[e];
			if (sc(n, t)) continue;
			if (n.kind === 4) {
				let e = ll(n.source, t);
				if (e !== cl) return e;
				continue;
			}
			let i = cc(n);
			if (t in i) return i[t];
		} else {
			let i = ac(r[e], n);
			if (t in i) return i[t];
		}
	}
	return cl;
}
function ul(e, t) {
	let n = sl(e);
	if (n !== void 0) return n.has(t);
	let r = e.sources, i = e.kinds;
	for (let e = r.length - 1; e >= 0; e--) if (fc(r[e], i[e], t)) return !0;
	return !1;
}
function dl(e, t, n, r, i) {
	let a = e.sources, o = e.kinds;
	for (let e = 0; e < a.length; e++) {
		let s = a[e], c = o[e], l;
		if (c === 1) {
			if (s.kind === 4) {
				t === void 0 ? t = [s] : t.push(s), dl(s.source, t, n, r, i), t.pop();
				continue;
			}
			l = s, c = s.kind, s = s.source;
		}
		s = ac(s, c);
		let u = n ? ec(s) : uc(s, c);
		for (let e = 0; e < u.length; e++) {
			let n = u[e];
			l !== void 0 && sc(l, n) || il(t, n) || fl(r, i, n, s);
		}
	}
}
function fl(e, t, n, r) {
	let i = e.indexOf(n);
	i !== -1 && (e.splice(i, 1), t !== null && t.splice(i, 1)), e.push(n), t !== null && t.push(r);
}
// node_modules/solid-js/dist/solid.js
var pl = {
	hydrating: !1,
	registry: void 0,
	done: !1
}, ml = (...e) => function(e, t) {
	return tc(eo(e, t));
}(...e), hl = function(e, t) {
	if (typeof e == "function") {
		let n = eo(e, t);
		return n.l &= -33, [tc(n), cs.bind(null, n)];
	}
	let n = function(e, t) {
		let n = {
			ye: t?.equals ?? uo,
			l: +!!t?.ownedWrite | (t?.ae ? 2 : 0),
			le: e,
			o: null,
			Ze: null,
			ie: z,
			ue: _,
			we: -1,
			T: null
		};
		return t?.unobserved && (G(n).Ye = t.unobserved), n;
	}(e, t);
	return us !== null && us(n), [tc(n), ss.bind(null, n)];
}, gl = function(e, t) {
	let n = ae(t);
	return ls(n, e, O.bind(n, !0));
}, _l = function(e, t, n) {
	ds(e, t, void 0, n);
}, eu = (...e) => function(e, t, n) {
	ds(e, t.effect || t, t.error, {
		user: !0,
		...n
	});
}(...e);
function tu(e, t, n, r) {
	return po(() => e(t || {}));
}
// node_modules/solid-js/dist/internal.js
var nu = function() {
	return W.R & i;
}, ru = pl, iu = {
	INPUT: {
		value: 1,
		defaultValue: 2,
		checked: 1,
		defaultChecked: 2
	},
	SELECT: { value: 1 },
	OPTION: {
		value: 1,
		selected: 1,
		defaultSelected: 2
	},
	TEXTAREA: {
		value: 1,
		defaultValue: 2
	},
	VIDEO: {
		muted: 1,
		defaultMuted: 2
	},
	AUDIO: {
		muted: 1,
		defaultMuted: 2
	}
}, au = /*#__PURE__*/ new Set([
	"innerHTML",
	"textContent",
	"innerText",
	"children"
]), K = /*#__PURE__*/ Symbol("slot"), ou = /*#__PURE__*/ Symbol("index"), su = /*#__PURE__*/ new Set([
	"beforeinput",
	"click",
	"dblclick",
	"contextmenu",
	"focusin",
	"focusout",
	"input",
	"keydown",
	"keyup",
	"mousedown",
	"mousemove",
	"mouseout",
	"mouseover",
	"mouseup",
	"pointerdown",
	"pointermove",
	"pointerout",
	"pointerover",
	"pointerup",
	"touchend",
	"touchmove",
	"touchstart"
]), cu = {
	svg: "http://www.w3.org/2000/svg",
	mathml: "http://www.w3.org/1998/Math/MathML",
	xlink: "http://www.w3.org/1999/xlink",
	xml: "http://www.w3.org/XML/1998/namespace"
}, lu = {
	transparent: !0,
	sync: !0
}, uu = { sync: !0 };
function du(e, t, n) {
	_l(e, t, n ? {
		sync: !0,
		...n,
		transparent: !n.scope
	} : lu);
}
function fu(e) {
	return E() ? ml(() => e(), uu) : e;
}
function pu(e, t, n, r) {
	let i = n.length, a = t.length, o = i, s = 0, c = 0, l, u, d, f;
	for (; s < a && t[s] === n[c];) s++, c++;
	if (s === a && c === o) return;
	let p = e.moveBefore && e.isConnected, m = r || e, h = (t, n) => {
		p && t.isConnected ? e.moveBefore(t, n) : e.insertBefore(t, n), (r || t[K]) && (t[K] = m);
	};
	if (!a) {
		for (let e of n) h(e, r);
		return;
	}
	let g = (t) => t && t.parentNode === e && (!(t = t[K]) || t === m), _ = (t) => {
		for (; t < i && !g(n[t]);) t++;
		return n[t] || (u && u.parentNode !== e ? r || null : u);
	};
	for (u = g(f = t[a - 1]) ? f.nextSibling : r || null; s < a || c < o;) if (t[s] === n[c]) s++, c++;
	else {
		for (; a > s && o > c && t[a - 1] === n[o - 1];) a--, o--;
		if (a === s) for (f = _(o); c < o;) h(n[c++], f);
		else if (!g(f = t[s])) s++;
		else if (n[c] === t[a - 1] && (f === n[o - 1] || !l && f === n[c + 1] && t[s + 1] === n[c + 2])) do
			h(t[--a], f), c++;
		while (s < a - 1 && c < o && f === n[o - 1] && n[c] === t[a - 1]);
		else if (c < o && f === n[o - 1] && t[s + 1] !== n[o - 2] && g(n[c]) && g(t[a - 1])) h(f, _(o)), s++, o--;
		else {
			if (!l) for (l = 1, d = c; d < o;) n[d][ou] = d++;
			if ((d = f[ou]) >= 0 && n[d] === f) {
				if (c < d && d < o) {
					let i = s, l = 1;
					for (; ++i < a && i < o && t[i] === n[d + l];) l++;
					if (l > d - c) for (; c < d;) h(n[c++], f);
					else {
						let t = n[c++];
						s++, p ? h(t, f) : e.replaceChild(t, f), (r || t[K]) && (t[K] = m);
					}
				} else s++;
			} else f.remove(), s++;
		}
	}
}
var mu = "_$$", hu = "_$SOLID_EVENT_OWNER", gu = Symbol(), _u = Object.prototype.hasOwnProperty, ed = {}, td = /* @__PURE__ */ new Set(), nd = /* @__PURE__ */ new Map();
function rd(e, t, n, r = {}) {
	let i;
	{
		let e = t;
		cd(e, e);
	}
	try {
		gl((a) => {
			i = a, r.onError && (E()[dn] = r.onError);
			let o = e();
			t === document ? du(() => nc(o), () => {}) : Y(t, () => o, t.firstChild ? null : void 0, n, {
				...r.insertOptions,
				schedule: !0
			});
		}, { id: r.renderId }), lr();
	} catch (e) {
		throw i && i(), sd(t), e;
	}
	return () => {
		i(), sd(t), t.textContent = "";
	};
}
function id(e, t, n) {
	let r = document.createElement("template");
	r.innerHTML = e;
	let i = r.content.firstChild;
	return n === 2 ? i.firstChild : i;
}
function ad(e, t) {
	let n;
	return (r) => (n || (n = id(e, r, t)), t === 1 ? document.importNode(n, !0) : n.cloneNode(!0));
}
function od(e) {
	for (let t of e) td.has(t) || (td.add(t), nd.forEach((e, n) => dd(t, n, e)));
}
function sd(e) {
	ld(e, e);
}
function cd(e, t = e) {
	if (!e || !t) return;
	let n = nd.get(e);
	n || nd.set(e, n = {
		owners: /* @__PURE__ */ new Map(),
		handlers: /* @__PURE__ */ new Map()
	}), n.owners.set(t, (n.owners.get(t) || 0) + 1), td.forEach((t) => dd(t, e, n));
}
function ld(e, t = e) {
	let n = nd.get(e);
	if (!n) return;
	let r = n.owners.get(t);
	r > 1 ? n.owners.set(t, r - 1) : n.owners.delete(t), n.owners.size || (n.handlers.forEach((t, n) => {
		e.removeEventListener(n, ud, !0), e.removeEventListener(n, t);
	}), nd.delete(e));
}
function ud(e) {
	delete e[hu];
}
function dd(e, t, n) {
	if (n.handlers.has(e)) return;
	let r = (e) => cp(e, t, n);
	n.handlers.set(e, r), t.addEventListener(e, ud, !0), t.addEventListener(e, r);
}
var fd = (e) => e.nodeType === 11 ? e.host : void 0, pd = (e) => e._$host || e.parentNode || fd(e);
function md(e, t) {
	let n = 0;
	for (; e;) {
		if (t.owners.has(e)) return {
			owner: e,
			distance: n
		};
		n++, e = pd(e);
	}
}
var hd = null, gd = [];
function _d(e, t) {
	for (let n = 0; n < e.length; n++) e[n](t);
}
function ef(e, t) {
	hd !== null && e._$claimed && gd.some((e) => e.includes(t.slice(t.indexOf(":") + 1))) && _d(hd, e);
}
function tf(e, t, n) {
	if (np(e)) return;
	let r = t === "multiple" && e.localName === "select";
	if (n == null || n === !1) e.removeAttribute(t);
	else if (e.setAttribute(t, n === !0 ? "" : n), r && !e._$multiple) {
		let t = e.options;
		for (let e = 0; e < t.length; e++) t[e].defaultSelected && (t[e].selected = !0);
	}
	r && (e._$multiple = !0), ef(e, t);
}
function nf(e, t, n, r) {
	np(e) || (r == null || r === !1 ? e.removeAttributeNS(t, n.indexOf(":") > -1 ? n.split(":").pop() : n) : e.setAttributeNS(t, n, r === !0 ? "" : r), ef(e, n));
}
function rf(e, t, n) {
	if (typeof t == "number" && (t = "" + t), typeof n == "number" && (n = "" + n), np(e)) {
		e._$classes = t && typeof t == "object" ? ip(t) : void 0;
		return;
	}
	if (t == null || t === !1) {
		(n || e._$classes) && (e.removeAttribute("class"), e._$classes = void 0);
		return;
	}
	if (typeof t == "string") {
		e._$classes && (e._$classes = void 0), t !== n && e.setAttribute("class", t);
		return;
	}
	let r;
	typeof n == "string" ? (r = {}, e.removeAttribute("class")) : r = e._$classes || ip(n || {}), t = ip(t);
	let i = Object.keys(t), a = Object.keys(r), o, s;
	for (o = 0, s = a.length; o < s; o++) {
		let n = a[o];
		n && n !== "undefined" && !_u.call(t, n) && e.classList.remove(n);
	}
	for (o = 0, s = i.length; o < s; o++) {
		let n = i[o], a = !!t[n];
		n && n !== "undefined" && r[n] !== a && a && e.classList.add(n);
	}
	e._$classes = t;
}
function af(e, t, n, r) {
	if (r) {
		let r = mu + t, i;
		Array.isArray(n) ? (i = n[1], e[r] = n[0]) : e[r] = n, e[`${r}Data`] = i;
	} else {
		if (Array.isArray(n)) {
			let r = n[0], i = (t) => r.call(e, n[1], t);
			return i[gu] = n, e.addEventListener(t, i), i;
		}
		return e.addEventListener(t, n, typeof n != "function" && n), n;
	}
}
function of(e, t, n) {
	if (np(e)) return;
	if (!t) {
		(n || e._$styles) && (tf(e, "style"), e._$styles = void 0);
		return;
	}
	let r = e.style;
	if (typeof t == "string") return e._$styles = void 0, r.cssText = t;
	typeof n == "string" && (r.cssText = "", n = void 0);
	let i = e._$styles, a, o;
	for (o in i || (i = e._$styles = n ? { ...n } : {}), i) _u.call(t, o) && t[o] != null || (r.removeProperty(o), delete i[o]);
	for (o in t) _u.call(t, o) && (a = t[o]) != null && a !== i[o] && (r.setProperty(o, a), i[o] = a);
}
function sf(e) {
	if (typeof e != "object" || !e) return e;
	if (Array.isArray(e)) return e.map(sf);
	if (e[ms] !== e) return e;
	let t = Reflect.ownKeys(e), n = {};
	for (let r = 0; r < t.length; r++) {
		let i = t[r];
		typeof i == "string" && (n[i] = e[i]);
	}
	return n;
}
function q(e, t, n, r, i, a) {
	let o = {}, s = hd !== null && (e.localName === "a" || e.localName === "form") ? E() : void 0, c = 0, l = (t) => {
		let n = t.ref;
		n !== o.ref && (typeof n == "function" || Array.isArray(n)) && hf(() => n, e), op = c, tp(e, t, !0, o, !0), op = 0, s !== void 0 && function(e, t) {
			return hd !== null && !e._$claimed && (e._$claimed = !0, t === void 0 ? _d(hd, e) : ls(t, () => _d(hd, e))), e;
		}(e, s);
	}, u = (e) => () => {
		let t = e();
		return c = nu(), t;
	};
	if (Array.isArray(t)) return du(u(() => ff({}, t, void 0, r)), l), !n && !(r !== void 0 && r("children")) && Y(e, () => {
		for (let e = t.length - 1; e >= 0; e--) {
			let n = lf(t[e]);
			if (n && uf(n, "children")) return df(n, "children");
		}
	}), o;
	if (du(u(() => {
		let e = lf(t), n = {}, i = tl(e);
		if (i !== void 0) return cf(n, i, r);
		if (e) {
			let t = el(e);
			t instanceof oc ? mf(n, t, 1, r) : t === void 0 ? mf(n, e, ms in e ? 2 : 0, r) : ff(n, t.sources, t.kinds, r);
		}
		return n;
	}), l), !n && !(r !== void 0 && r("children")) && t) {
		if (typeof t != "function" && gc(t)) {
			let n = Object.getOwnPropertyDescriptor(t, "children");
			n !== void 0 && (n.get === void 0 ? Y(e, n.value) : Y(e, () => t.children));
		} else Y(e, () => {
			let e = lf(t);
			return e && uf(e, "children") ? df(e, "children") : void 0;
		});
	}
	return o;
}
function cf(e, t, n) {
	for (let [r, i] of t) {
		if (typeof r != "string" || r === "children" || n !== void 0 && n(r)) continue;
		let t = i[r];
		e[r] = r === "style" || r === "class" ? sf(t) : t;
	}
	return e;
}
function lf(e) {
	return typeof e == "function" ? e() : e;
}
function uf(e, t) {
	let n = el(e);
	return n instanceof oc ? fc(n, 1, t) : t in e;
}
function df(e, t) {
	let n = el(e);
	return n instanceof oc ? pc(n, 1, t) : e[t];
}
function ff(e, t, n, r) {
	let i = [], a = [];
	for (let e = 0; e < t.length; e++) pf(i, a, t[e], n === void 0 ? 3 : n[e]);
	for (let t = 0; t < i.length; t++) mf(e, i[t], a[t], r, i, a, t + 1);
	return e;
}
function pf(e, t, n, r) {
	if (r !== 3) {
		e.push(n), t.push(r);
		return;
	}
	if (!(n = lf(n))) return;
	let i = el(n);
	if (i instanceof oc) e.push(i), t.push(1);
	else if (i !== void 0) {
		let n = i.sources, r = i.kinds;
		for (let i = 0; i < n.length; i++) pf(e, t, n[i], r[i]);
	} else e.push(n), t.push(ms in n ? 2 : 0);
}
function mf(e, t, n, r, i, a, o) {
	let s = dc(t, n);
	e: for (let c = 0; c < s.length; c++) {
		let l = s[c];
		if (typeof l != "string" || l === "children" || r !== void 0 && r(l)) continue;
		if (i !== void 0) {
			for (let e = o; e < i.length; e++) if (fc(i[e], a[e], l)) continue e;
		}
		let u = pc(t, n, l);
		e[l] = l === "style" || l === "class" ? sf(u) : u;
	}
}
function hf(e, t) {
	let n = po(e);
	n !== void 0 && ho(() => function(e, t) {
		Array.isArray(e) ? e.flat(1e400).forEach((e) => e && e(t)) : e(t);
	}(n, t));
}
var gf = { scope: !0 }, J = null, _f = null, ep = null;
function Y(e, t, n, r, i) {
	let a = n !== void 0;
	if (a && !r && (r = []), J !== null && (r = J.claimInitial(e, a, r)), typeof t != "function" && typeof (t = mp(t, r, a, !0)) != "function") {
		up(e, t, r, n), ep !== null && i && i.host && ep(t, i.host);
		return;
	}
	if (a && r.length === 0) {
		let t = document.createTextNode("");
		e.insertBefore(t, n), r = [t];
	}
	let o = !1;
	du(() => {
		J !== null && (r = J.reclaimRegion(r, e, n));
		let s = mp(t(), r, a, !0), c = o;
		return o = !0, typeof s == "function" ? (du(() => (J !== null && (r = J.reclaimRegion(r, e, n)), mp(s, r, a)), (t) => {
			r = up(e, t, r, n), ep !== null && i && i.host && ep(r, i.host);
		}, c && !(i && i.schedule) ? {
			...i,
			schedule: !0
		} : i), ed) : s;
	}, (t) => {
		t !== ed && (r = up(e, t, r, n), ep !== null && i && i.host && ep(r, i.host));
	}, t.$s ? i ? {
		...i,
		scope: !0
	} : gf : i);
}
function tp(e, t, n, r = {}, i = !1) {
	let a = e.nodeName;
	t || (t = {});
	for (let n in r) if (!(n in t)) {
		if (n === "children" || r[n] === null) continue;
		r[n] = sp(e, n, null, r[n], i, a);
	}
	for (let o in t) o === "children" ? n || up(e, mp(t.children, void 0, !1)) : r[o] = sp(e, o, t[o], r[o], i, a);
}
function np(e) {
	return !ru.hydrating || ru.isClaiming && !ru.isClaiming() ? !1 : !e || e.isConnected ? !0 : rp !== null && rp.claimed(e);
}
var rp = null;
function ip(e) {
	if (Array.isArray(e)) {
		let t = {};
		ap(e, t), e = t;
	}
	if (e && typeof e == "object") {
		let t = {}, n = Object.keys(e);
		for (let r = 0, i = n.length; r < i; r++) {
			let i = n[r];
			if (!e[i]) continue;
			let a = i.trim().split(/\s+/);
			for (let e = 0, n = a.length; e < n; e++) a[e] && (t[a[e]] = !0);
		}
		return t;
	}
	return e;
}
function ap(e, t) {
	for (let n = 0, r = e.length; n < r; n++) {
		let r = e[n];
		Array.isArray(r) ? ap(r, t) : typeof r == "object" && r ? Object.assign(t, r) : typeof r != "boolean" && (r || r === 0) && (t[r] = !0);
	}
}
var op = 0;
function sp(e, t, n, r, i, a) {
	if (t === "style") return of(e, n, r), n;
	if (t === "class") return rf(e, n, r), n;
	if (n === r && (op || iu[a]?.[t] !== 1)) return r;
	if (t === "ref") return !i && n && hf(() => n, e), n;
	let o, s = t.indexOf(":") > -1;
	if (!s && t.startsWith("on") && (o = t.charCodeAt(2)) > 64 && o < 91) {
		let i = t.slice(2).toLowerCase(), a = su.has(i);
		if (!a && r) {
			if (Array.isArray(n) && typeof r == "function" && r[gu] === n) return r;
			e.removeEventListener(i, r, typeof r != "function" && r);
		}
		if (a || n) {
			let t = af(e, i, n, a);
			if (a && od([i]), !a) return t;
		}
	} else if (s && t.slice(0, 5) === "prop:" || au.has(t) || iu[a]?.[t]) {
		if (s) t = t.slice(5);
		else if (np(e) && (t !== "value" || n == null || a !== "SELECT" || e.length)) return n;
		t === "value" && a === "SELECT" ? fp(e, n) : (t === "value" || t === "defaultValue") && (a === "INPUT" || a === "TEXTAREA") ? n == null && /^(checkbox|radio)$/.test(e.type) ? e.removeAttribute("value") : e[t] = n ?? "" : e[t] = n, ef(e, t);
	} else {
		let r = s && cu[t.split(":")[0]];
		r ? nf(e, r, t, n) : tf(e, t, n);
	}
	return n;
}
function cp(e, t, n) {
	if (J !== null && J.dedupEvent(e)) return;
	let r = e[hu], i;
	if (r) {
		if (r === !0 || r === t || !t.contains(r)) return;
		i = r;
	}
	let a = n.owners.size === 1 && n.owners.has(t) ? t : md(e.target, n)?.owner;
	if (!a || a === i) return;
	e[hu] = a;
	let o = i || e.target, s = mu + e.type, c = (t, n) => Object.defineProperty(e, t, {
		configurable: !0,
		value: n
	}), l = () => {
		let t = o[s];
		if (t && !o.disabled) {
			c("currentTarget", o);
			let n = o[`${s}Data`];
			if (n === void 0 ? typeof t == "function" ? t.call(o, e) : t.handleEvent(e) : t.call(o, n, e), e.cancelBubble) return;
		}
		let n = fd(o);
		return n && !n._$host && o.contains(e.target) && c("target", n), !0;
	}, u = () => o === a || o.parentNode === a, d = () => {
		for (; o && l() && !u();) o = pd(o);
	};
	if (i) i === e.target && (o = pd(i)), o && o !== a && d();
	else if (e.composedPath) {
		let t = e.composedPath();
		if (t.length) {
			c("target", t[0]);
			for (let e = 0; e < t.length && (o = t[e], l()); e++) {
				if (o._$host) {
					o = o._$host, d();
					break;
				}
				if (u()) break;
			}
		} else d();
	} else d();
	delete e.target, delete e.currentTarget;
}
function lp(e, t) {
	if (!ru.boundaryScopes?.size || !t?.forEach) return e;
	let n = [].concat(e ?? []), r;
	return t.forEach((e, i) => {
		let a = n.indexOf(t[i - 1]) + 1;
		n.includes(e) ? e._$u = 0 : e._$u && e.data != "" + n[a] && (n.splice(a, 0, e), r = n);
	}), r || e;
}
function up(e, t, n, r) {
	if (J !== null && np(e)) {
		if (t && t !== n) {
			let e = Array.isArray(t);
			for (let r of e ? t : [t]) if (r && r.nodeType) {
				if (!np(r)) return n;
			} else if (e && (typeof r == "string" || typeof r == "number")) return n;
			if (e && Array.isArray(n) && t.every((e) => n.includes(e))) return n.forEach((e) => t.includes(e) || (e._$u = 1)), n;
		}
		return t;
	}
	if (t === n) return t;
	if (J !== null && ru.hydrating && t && t.length !== 0) {
		let r = [].concat(n ?? []);
		if ([].concat(t).every((t) => (t === r[0] && r.shift(), t?.parentNode === e)) && !r.length) return t;
	}
	let i = typeof t;
	if (i === "string" || i === "number") {
		let r = typeof n;
		r === "string" || r === "number" ? e.firstChild.data = t : hp(e, n) ? e.textContent = t : (gp(e, n), e.insertBefore(document.createTextNode(t), e.firstChild));
	} else if (t === void 0) _p(e, n, r);
	else if (t.nodeType) Array.isArray(n) ? _p(e, n, r ?? null, t) : n != null && n.nodeType ? n.parentNode === e ? e.replaceChild(t, n) : e.appendChild(t) : n != null && e.firstChild ? e.replaceChild(t, e.firstChild) : e.appendChild(t), (r || t[K]) && (t[K] = r || e);
	else if (Array.isArray(t)) {
		let i = Array.isArray(n);
		for (let e = 0, r = t.length; e < r; e++) {
			let r = t[e], a = typeof r;
			if (a === "string" || a === "number") {
				let a = i ? n[e] : void 0;
				if (a && a.nodeType === 3) {
					let n = a._$d;
					n !== r && (n !== void 0 || a.data !== "" + r) && (a.data = a._$d = r), t[e] = a;
				} else t[e] = document.createTextNode(r);
			}
		}
		t.length === 0 ? _p(e, n, r) : i ? pu(e, n, t, r) : (n != null && _p(e, n), pu(e, [], t));
	}
	return _f && _f(e), t;
}
function dp(e) {
	(e = e.currentTarget || e)._$v = null, e.removeEventListener("change", dp, !0);
}
function fp(e, t) {
	let n = e._$v && e._$v.map;
	t != null && t.map ? n || e.addEventListener("change", dp, !0) : n && e.removeEventListener("change", dp, !0);
	let r = e._$n = (e._$n || 0) + 1;
	if (t == null) return e._$v = null, queueMicrotask(() => e._$n === r && (e.value = t)) || (e.value = t);
	e._$v = t, (_f || (_f = pp))(e), queueMicrotask(() => _f(e));
}
function pp(e) {
	e && e._$v == null && (e = e.parentNode);
	let t = e && e._$v;
	if (t != null) {
		if (t.map) {
			let n = [...e.options];
			for (let e = 0; e < n.length; e++) n[e].selected = t.some((t) => t == n[e].value);
			t.every((e) => n.some((t) => t.value == e)) && dp(e);
		} else e.value = t, e.selectedIndex > -1 && e.value == t && (e._$v = null);
	}
}
function mp(e, t, n, r) {
	if (e = nc(e, {
		skipNonRendered: !0,
		doNotUnwrap: r
	}), r && typeof e == "function") return e;
	if (n && !Array.isArray(e) && (e = [e ?? ""]), J !== null && (e = lp(e, t)), J !== null && ru.hydrating && Array.isArray(e)) for (let n = 0, r = e.length; n < r; n++) {
		let r = e[n], i = t && t[n], a = typeof r;
		(a === "string" || a === "number") && i && i.nodeType === 3 && np(i) && (e[n] = i);
	}
	return e;
}
function hp(e, t) {
	if (t == null) return !0;
	if (Array.isArray(t)) return t.length ? e.firstChild === t[0] && e.lastChild === t[t.length - 1] : e.firstChild === null;
	if (t === "") return e.firstChild === null;
	if (t.nodeType) return e.firstChild === t && e.lastChild === t;
	let n = e.firstChild;
	return n !== null && n.nodeType === 3 && e.lastChild === n;
}
function gp(e, t) {
	if (Array.isArray(t)) for (let n = 0; n < t.length; n++) {
		let r = t[n];
		r.parentNode === e && r.remove();
	}
	else if (t.nodeType) t.parentNode === e && t.remove();
	else {
		let t = e.firstChild;
		t && t.nodeType === 3 && t.remove();
	}
}
function _p(e, t, n, r) {
	if (n === void 0) return hp(e, t) ? e.textContent = "" : gp(e, t);
	if (t.length) {
		let i = !1;
		for (let a = t.length - 1; a >= 0; a--) {
			let o = t[a];
			if (r !== o) {
				let t = o[K], s = o.parentNode === e && (!t || t === (n || e));
				r && !i && !a ? s ? e.replaceChild(r, o) : e.insertBefore(r, n) : s && o.remove();
			} else i = !0;
		}
	} else r && e.insertBefore(r, n);
	r && (n || r[K]) && (r[K] = n || e);
}
// src/ui/console.css?inline
var em = "@font-face{font-family:Silkscreen;src:url(data:font/woff2;base64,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)format(\"woff2\");font-weight:400;font-style:normal;font-display:swap}:root{--bg:#0c061a;--glow:#260f4b;--header:#180d34;--header-rule:#7442e0;--panel:#100922;--panel-border:#9258f8;--panel-sheen:#ceaeff6e;--divider:#482a88;--pill-bg:#2c165c;--pill-border:#7448ce;--pill-text:#c6aef8;--row-sel:#582ab2;--row-sel-border:#ba8cff;--text:#f8f4ff;--text-sec:#c4b8e4;--muted:#8e78c6;--card:#180d34;--card-border:#482a88;--card-ridge:#2a1856;--card-sel:#261452;--dock:#140b2c;--dock-border:#4c2c92;--cta:#6a34d6;--cta-border:#dabeff;--slider-lo:#7e42ff;--slider-hi:#deccff;--slider-empty:#281848;--swatch:#a86cff;--mono-top:#ac76ff;--word-rim:#b07aff;--mono-deep:#7e42e8;--chrome:#f4eeff;--ok:#5ce088;--danger:#f26480;--danger-bg:#f2648029}*{box-sizing:border-box;-webkit-tap-highlight-color:transparent}html,body{margin:0;padding:0}body{background:radial-gradient(ellipse at 50% 0%, var(--glow) 0%, var(--bg) 68%);color:var(--text);background-attachment:fixed;min-height:100vh;padding-bottom:44px;font-family:-apple-system,BlinkMacSystemFont,SF Pro Rounded,Segoe UI,Roboto,sans-serif;transition:background-color .18s}.gb-pixel{letter-spacing:.04em;font-family:Silkscreen,ui-monospace,SF Mono,Menlo,monospace}.gb-mono{letter-spacing:.05em;font-family:ui-monospace,SF Mono,Menlo,Consolas,monospace}.gb-topbar{z-index:30;background:var(--header);border-bottom:2px solid var(--header-rule);position:sticky;top:0;box-shadow:0 4px #0201067a}.gb-topbar-inner{justify-content:space-between;align-items:center;gap:8px;max-width:560px;margin:0 auto;padding:10px 14px;display:flex}.gb-brand{align-items:center;gap:9px;min-width:0;text-decoration:none;display:flex}.gb-nav-back{border:2px solid var(--pill-border);background:var(--pill-bg);min-height:30px;color:var(--text);cursor:pointer;white-space:nowrap;border-radius:3px;align-items:center;gap:5px;padding:4px 10px 4px 7px;font-size:.68rem;display:inline-flex;box-shadow:2px 2px #02010680}.gb-nav-back:hover{border-color:var(--row-sel-border);background:var(--row-sel)}.gb-nav-back:active{transform:translate(1px,1px)}.gb-nav-title{color:var(--text);white-space:nowrap;text-overflow:ellipsis;font-size:.78rem;overflow:hidden}.gb-emblem{width:26px;height:26px;image-rendering:pixelated;flex:none}.gb-brand-name{color:var(--text);white-space:nowrap;text-shadow:0 2px #00000073;font-size:1rem}.gb-pill{background:var(--pill-bg);border:1px solid var(--pill-border);color:var(--pill-text);text-transform:uppercase;white-space:nowrap;border-radius:2px;align-items:center;gap:5px;padding:3px 7px;font-size:.64rem;display:inline-flex}.gb-pill.ok{color:var(--ok)}.gb-pill.saving{color:var(--slider-hi)}.gb-pill.danger{color:#ffb8c6;border-color:var(--danger);background:var(--danger-bg)}.gb-dot{background:currentColor;border-radius:1px;width:6px;height:6px}.gb-top-right{flex:none;align-items:center;gap:9px;display:flex}.gb-batt{color:var(--text-sec);align-items:center;gap:5px;font-size:.72rem;display:inline-flex}.gb-batt-icon{border:2px solid var(--text-sec);border-radius:1px;align-items:stretch;width:24px;height:12px;padding:1px;display:flex;position:relative}.gb-batt-icon:after{content:\"\";background:var(--text-sec);width:2px;height:4px;position:absolute;top:2px;right:-4px}.gb-batt-fill{background:var(--ok);height:100%;transition:width .22s}.gb-shell-fixed{width:100%;height:100vh;background:radial-gradient(ellipse at 50% 0%, var(--glow) 0%, var(--bg) 68%);flex-direction:column;height:100dvh;display:flex;position:fixed;top:0;bottom:0;left:0;right:0;overflow:hidden}.gb-shell-fixed .gb-topbar{padding-top:env(safe-area-inset-top,0px);flex:none;position:relative}.gb-scroll-area{-webkit-overflow-scrolling:touch;overscroll-behavior:contain;flex:auto;min-height:0;overflow:hidden auto}.gb-shell-fixed .gb-wrap{padding:10px 14px calc(18px + env(safe-area-inset-bottom,0px))}.gb-shell-fixed.has-footer .gb-wrap{padding-bottom:18px}.gb-fixed-toast{flex:none;width:100%;max-width:560px;margin:0 auto;padding:6px 14px 2px}.gb-fixed-toast .gb-toast{min-height:18px;margin:0}.gb-fixed-footer{z-index:30;background:var(--dock);border-top:2px solid var(--dock-border);padding:6px 10px calc(6px + env(safe-area-inset-bottom,0px));flex:none;box-shadow:0 -4px #02010673}.gb-fixed-footer-inner{max-width:560px;margin:0 auto}.gb-fixed-footer .gb-dock-tabs{box-shadow:none;background:0 0;border:none;margin-bottom:0;padding:0}.gb-wrap{max-width:560px;margin:0 auto;padding:12px 14px 0}.gb-toast{text-align:center;min-height:22px;color:var(--pill-text);margin:2px 0 10px;font-size:.84rem;font-weight:700}.gb-toast.err{color:#ffb8c6}.gb-dock-tabs{background:var(--dock);border:2px solid var(--dock-border);border-radius:3px;grid-template-columns:repeat(4,1fr);gap:6px;margin-bottom:14px;padding:5px;display:grid;box-shadow:4px 4px #020106a6}.gb-tab{min-height:44px;color:var(--text-sec);text-transform:uppercase;cursor:pointer;background:0 0;border:1px solid #0000;border-radius:2px;flex-direction:column;justify-content:center;align-items:center;gap:3px;padding:6px 4px;font-size:.64rem;display:flex}.gb-tab.active{background:var(--row-sel);border-color:var(--row-sel-border);color:var(--text)}.gb-tab-ico{justify-content:center;align-items:center;line-height:1;display:inline-flex}.gb-panel{background:var(--panel);border:2px solid var(--panel-border);box-shadow:inset 0 1px 0 var(--panel-sheen), 4px 4px 0 #020106b8;border-radius:3px;margin-bottom:14px;overflow:hidden}.gb-panel-head{background:var(--header);border-bottom:1px solid var(--divider);justify-content:space-between;align-items:center;gap:8px;padding:9px 13px;display:flex}.gb-panel-title{text-transform:uppercase;color:var(--text);margin:0;font-size:.74rem}.gb-panel-body{padding:13px}.gb-help{color:var(--text-sec);margin:0 0 12px;font-size:.85rem;line-height:1.46}.gb-sub{color:var(--muted);font-size:.78rem;line-height:1.4}.gb-swatches{grid-template-columns:repeat(5,1fr);gap:6px;display:grid}.gb-swatch-btn{border:2px solid var(--card-border);background:var(--card);min-height:54px;color:var(--text-sec);cursor:pointer;text-transform:uppercase;border-radius:3px;flex-direction:column;justify-content:center;align-items:center;gap:5px;padding:7px 2px;font-size:.62rem;display:flex}.gb-swatch-btn.active{background:var(--row-sel);border-color:var(--row-sel-border);color:var(--text);box-shadow:0 0 0 1px var(--panel-sheen)}.gb-swatch-dot{border:2px solid #ffffffc7;border-radius:2px;width:16px;height:16px;box-shadow:0 1px #00000080}.gb-swatch-strip{align-items:center;gap:6px;display:inline-flex}.gb-swatch-mini{border:2px solid var(--card-border);background:var(--card);cursor:pointer;border-radius:2px;justify-content:center;align-items:center;width:22px;height:22px;padding:0;display:inline-flex}.gb-swatch-mini.active{border-color:var(--text);box-shadow:0 0 0 1px var(--panel-sheen)}.gb-swatch-mini-dot{border-radius:1px;width:12px;height:12px}.gb-slider-block{margin-bottom:14px}.gb-slider-head{justify-content:space-between;align-items:baseline;margin-bottom:7px;display:flex}.gb-slider-label{color:var(--text);font-size:.88rem;font-weight:700}.gb-slider-val{color:var(--pill-text);font-size:.76rem}input[type=range].gb-range{-webkit-appearance:none;appearance:none;border:2px solid var(--card-border);background:var(--slider-empty);cursor:pointer;border-radius:2px;outline:none;width:100%;height:16px}input[type=range].gb-range::-webkit-slider-thumb{-webkit-appearance:none;appearance:none;background:var(--text);border:2px solid var(--panel-border);cursor:pointer;border-radius:2px;width:24px;height:24px;box-shadow:2px 2px #000000a6}input[type=range].gb-range::-moz-range-thumb{background:var(--text);border:2px solid var(--panel-border);cursor:pointer;border-radius:2px;width:22px;height:22px;box-shadow:2px 2px #000000a6}.gb-toggle-row{background:var(--card);border:1px solid var(--card-border);cursor:pointer;border-radius:3px;justify-content:space-between;align-items:center;gap:12px;margin-bottom:10px;padding:10px 11px;display:flex}.gb-toggle-row:last-child{margin-bottom:0}.gb-toggle-title{color:var(--text);font-size:.9rem;font-weight:700}.gb-toggle-desc{color:var(--text-sec);margin-top:2px;font-size:.76rem}.gb-switch{cursor:pointer;flex:none;width:58px;height:30px;display:inline-block;position:relative}.gb-switch input{opacity:0;width:0;height:0;position:absolute}.gb-switch-track{background:var(--bg);border:2px solid var(--card-border);border-radius:3px;transition:background-color .14s,border-color .14s;position:absolute;top:0;bottom:0;left:0;right:0}.gb-switch-track:before{content:\"OFF\";letter-spacing:.04em;color:var(--muted);font-family:ui-monospace,SF Mono,Menlo,monospace;font-size:.58rem;font-weight:900;position:absolute;top:50%;right:5px;transform:translateY(-50%)}.gb-switch-track:after{content:\"\";background:var(--text-sec);border-radius:2px;width:22px;height:22px;transition:transform .14s,background-color .14s;position:absolute;top:2px;left:2px}.gb-switch input:checked+.gb-switch-track{background:var(--ok);border-color:var(--text)}.gb-switch input:checked+.gb-switch-track:before{content:\"ON\";color:var(--bg);left:7px;right:auto}.gb-switch input:checked+.gb-switch-track:after{background:var(--bg);transform:translate(28px)}.gb-radio-card{border:2px solid var(--card-border);background:var(--bg);cursor:pointer;opacity:.76;border-left-width:5px;border-radius:3px;align-items:flex-start;gap:11px;margin-bottom:9px;padding:11px 12px;transition:background-color .14s,border-color .14s,opacity .14s;display:flex}.gb-radio-card:last-child{margin-bottom:0}.gb-radio-card.active{background:var(--row-sel);border-color:var(--row-sel-border);border-left-color:var(--ok);opacity:1;box-shadow:3px 3px #0201068c}.gb-radio-dot{border:2px solid var(--muted);background:var(--panel);color:#0000;border-radius:50%;flex:none;justify-content:center;align-items:center;width:22px;height:22px;margin-top:1px;font-size:.85rem;font-weight:900;line-height:1;display:flex}.gb-radio-card.active .gb-radio-dot{border-color:var(--ok);background:var(--ok);color:var(--bg)}.gb-radio-dot:after{content:\"✓\"}.gb-radio-content{flex:auto;min-width:0}.gb-radio-head{justify-content:space-between;align-items:center;gap:8px;display:flex}.gb-radio-title{color:var(--text);font-size:.9rem;font-weight:800}.gb-radio-tag{background:var(--ok);color:var(--bg);border-radius:2px;flex:none;padding:2px 6px;font-size:.58rem;display:none}.gb-radio-card.active .gb-radio-tag{display:inline-block}.gb-radio-desc{color:var(--text-sec);margin-top:3px;font-size:.77rem;line-height:1.38}.gb-phys-wrap{--notch:18px;--bdr:2px;filter:drop-shadow(4px 5px #020106b8);transition:transform .15s,filter .15s;display:block;position:relative}.gb-phys-wrap.interactive:hover{filter:drop-shadow(0 0 8px var(--panel-sheen)) drop-shadow(4px 8px 0 #020106c2);transform:translateY(-4px)}.gb-phys-wrap.dimmed{opacity:.58}.gb-phys-border{background:var(--card-border);padding:var(--bdr);clip-path:polygon(0 0, calc(100% - var(--notch)) 0, calc(100% - var(--notch)) var(--notch), 100% var(--notch), 100% 100%, 0 100%);transition:background-color .15s}.gb-phys-wrap.interactive:hover .gb-phys-border{background:var(--row-sel-border)}.gb-phys-body{background:linear-gradient(165deg, var(--card-sel) 0%, var(--card) 38%, var(--panel) 100%);clip-path:polygon(0 0, calc(100% - var(--notch) + var(--bdr)) 0, calc(100% - var(--notch) + var(--bdr)) calc(var(--notch) - var(--bdr)), 100% calc(var(--notch) - var(--bdr)), 100% 100%, 0 100%);box-shadow:inset 1px 1px 0 var(--panel-sheen), inset -2px -2px 0 #0201068c;padding:7px 10px 8px;position:relative}.gb-phys-body:before,.gb-phys-body:after{content:\"\";background:var(--card-ridge);width:3px;height:26px;position:absolute;bottom:14px;box-shadow:inset 0 1px #0000008c}.gb-phys-body:before{left:2px}.gb-phys-body:after{right:2px}.gb-phys-top{padding-right:calc(var(--notch) - 4px);align-items:center;gap:6px;margin-bottom:8px;display:flex}.gb-phys-ribs{background:repeating-linear-gradient(to bottom, var(--card-ridge) 0px, var(--card-ridge) 2px, #ffffff1a 2px, #ffffff1a 3px, transparent 3px, transparent 4px);border-radius:1px;flex:auto;height:15px}.gb-phys-pill{background:var(--bg);border:1px solid var(--card-ridge);box-shadow:inset 0 1px 2px #000000b3, 0 1px 0 var(--panel-sheen);color:var(--pill-text);letter-spacing:.06em;-webkit-user-select:none;user-select:none;border-radius:999px;flex:none;padding:2px 8px;font-size:.54rem;line-height:1.2}.gb-phys-well{background:var(--bg);border:2px solid var(--card-ridge);box-shadow:inset 0 2px 4px #000000bf, 0 1px 0 var(--panel-sheen);border-radius:3px;margin-bottom:9px;padding:3px}.gb-phys-cover{aspect-ratio:4/3;object-fit:cover;width:100%;image-rendering:pixelated;border:1px solid var(--divider);background:var(--bg);border-radius:1px;display:block}.gb-phys-arrow{border-left:9px solid #0000;border-right:9px solid #0000;border-top:8px solid var(--card-ridge);width:0;height:0;filter:drop-shadow(0 -1px 0 var(--panel-sheen));margin:8px auto 1px;transition:border-top-color .15s}.gb-phys-wrap.interactive:hover .gb-phys-arrow{border-top-color:var(--ok)}.gb-phys-mini{--notch:10px;--bdr:2px;filter:drop-shadow(2px 3px #020106b3);flex:0 0 84px;width:84px}.gb-phys-mini .gb-phys-body{padding:4px 5px}.gb-phys-mini .gb-phys-body:before,.gb-phys-mini .gb-phys-body:after{width:2px;height:14px;bottom:7px}.gb-phys-mini .gb-phys-top{padding-right:calc(var(--notch) - 2px);gap:3px;margin-bottom:4px}.gb-phys-mini .gb-phys-ribs{background:repeating-linear-gradient(to bottom, var(--card-ridge) 0px, var(--card-ridge) 1px, transparent 1px, transparent 3px);height:9px}.gb-phys-mini .gb-phys-pill{padding:1px 4px;font-size:.42rem}.gb-phys-mini .gb-phys-well{border-width:1px;margin-bottom:4px;padding:2px}.gb-phys-mini .gb-phys-arrow{border-top-width:5px;border-left-width:6px;border-right-width:6px;margin:3px auto 0}.gb-cart{background:var(--card);border:2px solid var(--card-border);border-radius:3px;margin-bottom:10px;padding:10px;box-shadow:3px 3px #02010694}.gb-cart:last-child{margin-bottom:0}.gb-cart.dimmed{opacity:.62}.gb-cart-main{align-items:center;gap:12px;display:flex}.gb-cart-info{flex:auto;min-width:0}.gb-cart-title{color:var(--text);flex-wrap:wrap;align-items:center;gap:6px;font-size:.96rem;font-weight:800;display:flex}.gb-esrb{background:var(--pill-bg);border:1px solid var(--pill-border);color:var(--pill-text);border-radius:2px;padding:2px 5px;font-size:.6rem;display:inline-block}.gb-cart-meta{color:var(--text-sec);margin-top:4px;font-size:.77rem;line-height:1.38}.gb-cart-footer{border-top:1px solid var(--divider);margin-top:10px;padding-top:9px}.gb-row{flex-wrap:wrap;align-items:center;gap:8px;display:flex}.gb-grid2{grid-template-columns:1fr 1fr;gap:10px;display:grid}.gb-btn{border:2px solid var(--card-border);background:var(--card);min-height:44px;color:var(--text);letter-spacing:.04em;cursor:pointer;text-align:center;border-radius:3px;flex:auto;justify-content:center;align-items:center;gap:6px;padding:10px 13px;font-size:.84rem;font-weight:800;text-decoration:none;display:inline-flex;box-shadow:2px 2px #0201068c}.gb-btn:active{transform:translate(1px,1px);box-shadow:1px 1px #0201068c}.gb-btn.primary{background:var(--cta);border-color:var(--cta-border);color:var(--text)}.gb-btn.danger{background:var(--danger-bg);border-color:var(--danger);color:#ffb8c6}.gb-btn.ghost{box-shadow:none;color:var(--muted);background:0 0;border-color:#0000}.gb-btn.sm{flex:none;min-height:34px;padding:6px 10px;font-size:.75rem}.gb-field{margin-bottom:12px}.gb-field:last-child{margin-bottom:0}.gb-field label{color:var(--text-sec);justify-content:space-between;margin-bottom:5px;font-size:.8rem;font-weight:700;display:flex}.gb-input,.gb-select{border:2px solid var(--card-border);background:var(--bg);width:100%;min-height:42px;color:var(--text);border-radius:3px;outline:none;padding:9px 11px;font-size:.94rem}.gb-input:focus,.gb-select:focus{border-color:var(--row-sel-border)}.gb-hero-stat{background:var(--card);border:1px solid var(--card-border);border-radius:3px;justify-content:space-between;align-items:center;gap:10px;margin-bottom:12px;padding:12px;display:flex}.gb-hero-k{text-transform:uppercase;color:var(--muted);font-size:.66rem}.gb-hero-v{color:var(--text);margin-top:3px;font-size:1.15rem}.gb-details summary{color:var(--pill-text);cursor:pointer;justify-content:space-between;align-items:center;font-size:.76rem;font-weight:700;list-style:none;display:flex}.gb-details summary::-webkit-details-marker{display:none}.gb-advanced{border:1px solid var(--card-border);background:var(--dock);border-radius:3px;margin-top:6px}.gb-advanced>summary{text-transform:uppercase;color:var(--muted);cursor:pointer;padding:11px 13px;font-size:.72rem}.gb-adv-body{border-top:1px solid var(--divider);padding:0 13px 13px}.gb-adv-section{border-top:1px solid var(--divider);margin-top:12px;padding-top:12px}.gb-adv-section:first-child{border-top:none;margin-top:0}.gb-code-box{background:var(--bg);border:1px solid var(--card-border);color:var(--text-sec);word-break:break-all;border-radius:3px;padding:9px 10px;font-size:.72rem;line-height:1.45}.gb-pre{background:var(--bg);border:1px solid var(--card-border);color:var(--text-sec);border-radius:3px;max-height:200px;margin:8px 0 0;padding:9px;font-size:.7rem;overflow-x:auto}.gb-muted-block{opacity:.5;pointer-events:none}", tm = ".gb-sim-stage{flex-direction:column;align-items:center;gap:12px;padding-bottom:8px;display:flex}.gb-sim-device{background:linear-gradient(165deg, var(--card-sel) 0%, var(--card) 42%, var(--panel) 100%);border:2px solid var(--panel-border);width:100%;max-width:440px;box-shadow:inset 1px 2px 0 var(--panel-sheen), inset -2px -4px 0 #02010694, 0 12px 32px #020106b8, 5px 6px 0 #020106a6;-webkit-user-select:none;user-select:none;border-radius:22px 22px 34px 34px;padding:12px 14px 18px;position:relative}.gb-sim-topbar{justify-content:space-between;align-items:center;gap:8px;margin-bottom:10px;padding:0 2px;display:flex}.gb-sim-led-group{color:var(--pill-text);letter-spacing:.08em;align-items:center;gap:6px;font-size:.58rem;display:inline-flex}.gb-sim-led{background:var(--ok);width:8px;height:8px;box-shadow:0 0 8px var(--ok);border-radius:50%}.gb-sim-led.loading{background:var(--slider-hi);box-shadow:0 0 8px var(--slider-hi)}.gb-sim-led.error{background:var(--danger);box-shadow:0 0 8px var(--danger)}.gb-sim-model{color:var(--muted);letter-spacing:.12em;font-size:.62rem}.gb-sim-hw-actions{align-items:center;gap:6px;display:inline-flex}.gb-sim-mini-btn{border:1px solid var(--card-border);background:var(--dock);height:26px;color:var(--text-sec);cursor:pointer;touch-action:manipulation;border-radius:4px;justify-content:center;align-items:center;gap:4px;padding:0 8px;font-size:.6rem;display:inline-flex}.gb-sim-mini-btn:hover{border-color:var(--row-sel-border);color:var(--text)}.gb-sim-mini-btn.active{background:var(--row-sel);border-color:var(--row-sel-border);color:var(--text)}.gb-sim-bezel{border:2px solid var(--card-ridge);box-shadow:inset 0 2px 8px #000000e6, 0 1px 0 var(--panel-sheen);background:#07050c;border-radius:12px;margin-bottom:12px;padding:10px 10px 8px}.gb-sim-viewport{aspect-ratio:4/3;background:#040308;border:1px solid #ffffff14;border-radius:4px;width:100%;position:relative;overflow:hidden}.gb-sim-canvas{width:100%;height:100%;image-rendering:pixelated;image-rendering:crisp-edges;display:block}.gb-sim-sheen{pointer-events:none;background:linear-gradient(135deg,#ffffff12 0%,#0000 40% 100%);position:absolute;top:0;bottom:0;left:0;right:0}.gb-sim-overlay{text-align:center;color:var(--text);background:#080512e0;flex-direction:column;justify-content:center;align-items:center;gap:10px;padding:16px;display:flex;position:absolute;top:0;bottom:0;left:0;right:0}.gb-sim-audio-pill{border:1px solid var(--cta-border);color:var(--text);cursor:pointer;white-space:nowrap;background:#100922eb;border-radius:999px;align-items:center;gap:5px;padding:5px 10px;font-size:.66rem;font-weight:700;display:inline-flex;position:absolute;bottom:8px;left:50%;transform:translate(-50%);box-shadow:0 3px 10px #0000008c}.gb-sim-bezel-foot{color:#ffffff73;letter-spacing:.1em;justify-content:space-between;align-items:center;margin-top:6px;padding:0 2px;font-size:.54rem;display:flex}.gb-sim-shoulders{justify-content:space-between;gap:12px;margin-bottom:12px;display:flex}.gb-sim-shoulder-btn{border:2px solid var(--card-border);background:var(--dock);height:28px;color:var(--text-sec);letter-spacing:.08em;cursor:pointer;touch-action:none;border-radius:6px;flex:0 0 88px;font-size:.66rem;font-weight:800;box-shadow:0 3px #020106b3}.gb-sim-shoulder-btn.pressed,.gb-sim-shoulder-btn:active{background:var(--row-sel);border-color:var(--row-sel-border);color:var(--text);transform:translateY(2px);box-shadow:0 1px #020106b3}.gb-sim-deck{justify-content:space-between;align-items:center;gap:8px;padding:4px 4px 12px;display:flex}.gb-sim-dpad{touch-action:none;flex:0 0 118px;width:118px;height:118px;position:relative}.gb-sim-dpad-arm{border:2px solid var(--card-border);background:linear-gradient(180deg, var(--dock) 0%, #0b0716 100%);color:var(--text-sec);cursor:pointer;touch-action:none;justify-content:center;align-items:center;padding:0;font-size:.72rem;display:flex;position:absolute;box-shadow:0 3px #020106c7}.gb-sim-dpad-arm.pressed,.gb-sim-dpad-arm:active{background:var(--row-sel);border-color:var(--row-sel-border);color:var(--text)}.gb-sim-dpad-up{border-bottom:none;border-radius:7px 7px 0 0;width:40px;height:42px;top:0;left:39px}.gb-sim-dpad-down{border-top:none;border-radius:0 0 7px 7px;width:40px;height:42px;bottom:0;left:39px}.gb-sim-dpad-left{border-right:none;border-radius:7px 0 0 7px;width:42px;height:40px;top:39px;left:0}.gb-sim-dpad-right{border-left:none;border-radius:0 7px 7px 0;width:42px;height:40px;top:39px;right:0}.gb-sim-dpad-center{pointer-events:none;background:#0d0818;justify-content:center;align-items:center;width:40px;height:40px;display:flex;position:absolute;top:39px;left:39px}.gb-sim-dpad-center:after{content:\"\";background:radial-gradient(circle at 35% 35%,#ffffff14,#000000a6);border-radius:50%;width:16px;height:16px}.gb-sim-center-col{flex-direction:column;align-items:center;gap:5px;display:flex}.gb-sim-menu-btn{border:2px solid var(--card-border);background:var(--dock);width:34px;height:34px;color:var(--pill-text);cursor:pointer;touch-action:manipulation;border-radius:50%;font-size:.72rem;font-weight:800;box-shadow:0 3px #020106bf}.gb-sim-menu-btn:active{transform:translateY(2px);box-shadow:0 1px #020106bf}.gb-sim-caption{color:var(--muted);letter-spacing:.08em;text-transform:uppercase;font-size:.52rem}.gb-sim-abxy{touch-action:none;flex:0 0 118px;width:118px;height:118px;position:relative}.gb-sim-face-btn{border:2px solid var(--card-border);background:radial-gradient(circle at 35% 30%, var(--card-sel), var(--dock));width:38px;height:38px;color:var(--text);cursor:pointer;touch-action:none;box-shadow:inset 0 1px 1px var(--panel-sheen), 0 3px 0 #020106cc;border-radius:50%;font-size:.78rem;font-weight:900;position:absolute}.gb-sim-face-btn.pressed,.gb-sim-face-btn:active{background:var(--cta);border-color:var(--cta-border);transform:translateY(2px);box-shadow:0 1px #020106cc}.gb-sim-btn-x{top:2px;left:40px}.gb-sim-btn-y{top:40px;left:2px}.gb-sim-btn-a{border-color:var(--cta-border);top:40px;right:2px}.gb-sim-btn-b{bottom:2px;left:40px}.gb-sim-bottom-row{justify-content:space-between;align-items:center;gap:12px;padding:2px 14px 0;display:flex}.gb-sim-pill-col{flex-direction:column;align-items:center;gap:5px;display:flex}.gb-sim-pill-btn{border:2px solid var(--card-border);background:var(--dock);cursor:pointer;touch-action:none;border-radius:999px;width:48px;height:15px;transform:rotate(-14deg);box-shadow:0 3px #020106bf}.gb-sim-pill-btn.pressed,.gb-sim-pill-btn:active{background:var(--row-sel);border-color:var(--row-sel-border);transform:rotate(-14deg)translateY(2px);box-shadow:0 1px #020106bf}.gb-sim-speaker{opacity:.55;grid-template-columns:repeat(5,5px);gap:4px;display:grid}.gb-sim-speaker span{background:#000000bf;border-radius:50%;width:5px;height:5px;box-shadow:inset 0 1px #ffffff14}.gb-sim-legend{background:var(--dock);border:1px solid var(--card-border);width:100%;max-width:440px;color:var(--text-sec);border-radius:4px;flex-wrap:wrap;justify-content:center;align-items:center;gap:6px 10px;padding:8px 10px;font-size:.7rem;display:flex}.gb-sim-legend kbd{border:1px solid var(--card-border);background:var(--bg);color:var(--text);border-radius:2px;padding:1px 5px;font-family:ui-monospace,SF Mono,Menlo,monospace;font-size:.66rem;display:inline-block}.gb-sim-gp-badge{border:1px solid var(--pill-border);background:var(--pill-bg);color:var(--pill-text);border-radius:2px;padding:2px 6px;font-size:.62rem}.gb-sim-gp-badge.connected{color:var(--ok);border-color:var(--ok)}@media (max-width:420px){.gb-sim-device{border-radius:18px 18px 26px 26px;padding:10px 10px 16px}.gb-sim-dpad,.gb-sim-abxy{transform:scale(.94)}}", nm = [
	{
		id: "purple",
		protoKey: "COLOR_THEME_PURPLE",
		label: "PURPLE",
		shortLabel: "Purple",
		bg: "#0c061a",
		glow: "#26104e",
		header: "#180d34",
		headerRule: "#7442e0",
		panel: "#100922",
		panelBorder: "#9258f8",
		panelSheen: "rgba(206, 174, 255, 0.43)",
		divider: "#482a88",
		pillBg: "#2c165c",
		pillBorder: "#7448ce",
		pillText: "#c6aef8",
		rowSel: "#582ab2",
		rowSelBorder: "#ba8cff",
		text: "#f8f4ff",
		textSec: "#c4b8e4",
		muted: "#8e78c6",
		card: "#180d34",
		cardBorder: "#482a88",
		cardRidge: "#2a1856",
		cardSel: "#261452",
		dock: "#140b2c",
		dockBorder: "#4c2c92",
		cta: "#6a34d6",
		ctaBorder: "#dabeff",
		sliderLo: "#7e42ff",
		sliderHi: "#deccff",
		sliderEmpty: "#281848",
		swatch: "#a86cff",
		monoTop: "#ac76ff",
		wordRim: "#b07aff",
		monoDeep: "#7e42e8",
		chrome: "#f4eeff",
		qrBg: "#b892ff",
		qrModule: "#140830",
		qrFinder: "#3a1280"
	},
	{
		id: "ruby",
		protoKey: "COLOR_THEME_RUBY",
		label: "RUBY RED",
		shortLabel: "Ruby",
		bg: "#160509",
		glow: "#4b0f1c",
		header: "#2e0a12",
		headerRule: "#da2e50",
		panel: "#1e070d",
		panelBorder: "#ec4262",
		panelSheen: "rgba(255, 176, 192, 0.43)",
		divider: "#801c30",
		pillBg: "#541020",
		pillBorder: "#c63452",
		pillText: "#ffbac8",
		rowSel: "#a41834",
		rowSelBorder: "#ff8aa2",
		text: "#fff4f6",
		textSec: "#eac2ca",
		muted: "#be7888",
		card: "#2c0a12",
		cardBorder: "#7e1c30",
		cardRidge: "#4e1220",
		cardSel: "#4a101e",
		dock: "#24080f",
		dockBorder: "#862036",
		cta: "#c61e3e",
		ctaBorder: "#ffbcca",
		sliderLo: "#e02a4c",
		sliderHi: "#ffc6d2",
		sliderEmpty: "#40121c",
		swatch: "#f84262",
		monoTop: "#ff748c",
		wordRim: "#ff7e96",
		monoDeep: "#e42e50",
		chrome: "#fff2f5",
		qrBg: "#fc88a2",
		qrModule: "#26060e",
		qrFinder: "#740e26"
	},
	{
		id: "teal",
		protoKey: "COLOR_THEME_TEAL",
		label: "TEAL",
		shortLabel: "Teal",
		bg: "#031812",
		glow: "#09533d",
		header: "#062a1f",
		headerRule: "#1ace9a",
		panel: "#051c15",
		panelBorder: "#24e0aa",
		panelSheen: "rgba(152, 254, 222, 0.43)",
		divider: "#107054",
		pillBg: "#0a4a38",
		pillBorder: "#20c090",
		pillText: "#a0fade",
		rowSel: "#0e8c66",
		rowSelBorder: "#6af8cc",
		text: "#ecfff8",
		textSec: "#b2e8d6",
		muted: "#60b89a",
		card: "#07281e",
		cardBorder: "#147658",
		cardRidge: "#0c4836",
		cardSel: "#0b4634",
		dock: "#052219",
		dockBorder: "#167c5c",
		cta: "#0ea478",
		ctaBorder: "#9efee0",
		sliderLo: "#12c692",
		sliderHi: "#aafee4",
		sliderEmpty: "#0c3a2c",
		swatch: "#20e2a8",
		monoTop: "#52f0be",
		wordRim: "#5ef4c4",
		monoDeep: "#1cca98",
		chrome: "#ecfff8",
		qrBg: "#58e8bc",
		qrModule: "#04241a",
		qrFinder: "#0a6046"
	},
	{
		id: "stealth",
		protoKey: "COLOR_THEME_STEALTH",
		label: "STEALTH BLACK",
		shortLabel: "Stealth",
		bg: "#070709",
		glow: "#1b1d23",
		header: "#101114",
		headerRule: "#767a86",
		panel: "#0c0d10",
		panelBorder: "#989ca8",
		panelSheen: "rgba(224, 228, 236, 0.39)",
		divider: "#3e414a",
		pillBg: "#1e2026",
		pillBorder: "#6e727e",
		pillText: "#d2d6e0",
		rowSel: "#424650",
		rowSelBorder: "#d6dae4",
		text: "#f8f9fc",
		textSec: "#c4c8d2",
		muted: "#808490",
		card: "#121317",
		cardBorder: "#40434c",
		cardRidge: "#24262c",
		cardSel: "#202228",
		dock: "#0f1013",
		dockBorder: "#424650",
		cta: "#4e525e",
		ctaBorder: "#e4e8f0",
		sliderLo: "#7a7e8a",
		sliderHi: "#eef0f6",
		sliderEmpty: "#22242a",
		swatch: "#b8bcc6",
		monoTop: "#c6cad4",
		wordRim: "#bcc0ca",
		monoDeep: "#787c86",
		chrome: "#fafafe",
		qrBg: "#a8aebc",
		qrModule: "#0e0f14",
		qrFinder: "#2e323e"
	},
	{
		id: "forest",
		protoKey: "COLOR_THEME_FOREST",
		label: "FOREST GREEN",
		shortLabel: "Forest",
		bg: "#042312",
		glow: "#0d5a2d",
		header: "#073019",
		headerRule: "#26ba62",
		panel: "#042312",
		panelBorder: "#34ce70",
		panelSheen: "rgba(162, 248, 192, 0.43)",
		divider: "#146636",
		pillBg: "#0c4424",
		pillBorder: "#2aae5c",
		pillText: "#acf6c6",
		rowSel: "#12763c",
		rowSelBorder: "#7cf2a4",
		text: "#eefcf3",
		textSec: "#b6e2c6",
		muted: "#68ac80",
		card: "#082e18",
		cardBorder: "#186c3a",
		cardRidge: "#0e4224",
		cardSel: "#0e4826",
		dock: "#062814",
		dockBorder: "#1a723e",
		cta: "#148e46",
		ctaBorder: "#a6f8c2",
		sliderLo: "#1cb258",
		sliderHi: "#b2faca",
		sliderEmpty: "#0e3820",
		swatch: "#2cc668",
		monoTop: "#5ee48a",
		wordRim: "#6cec96",
		monoDeep: "#26b65e",
		chrome: "#eefcf3",
		qrBg: "#5ed686",
		qrModule: "#042312",
		qrFinder: "#0e5c2e"
	}
], rm = Object.fromEntries(nm.map((e) => [e.protoKey, e]));
// src/ui/theme.ts
function im(e) {
	let t = (e ?? "").trim();
	if (t && rm[t]) return rm[t];
	let n = "COLOR_THEME_" + t.toUpperCase();
	return rm[n] ? rm[n] : nm[0];
}
function am(e) {
	let t = im(e), n = document.documentElement.style;
	return n.setProperty("--bg", t.bg), n.setProperty("--glow", t.glow), n.setProperty("--header", t.header), n.setProperty("--header-rule", t.headerRule), n.setProperty("--panel", t.panel), n.setProperty("--panel-border", t.panelBorder), n.setProperty("--panel-sheen", t.panelSheen), n.setProperty("--divider", t.divider), n.setProperty("--pill-bg", t.pillBg), n.setProperty("--pill-border", t.pillBorder), n.setProperty("--pill-text", t.pillText), n.setProperty("--row-sel", t.rowSel), n.setProperty("--row-sel-border", t.rowSelBorder), n.setProperty("--text", t.text), n.setProperty("--text-sec", t.textSec), n.setProperty("--muted", t.muted), n.setProperty("--card", t.card), n.setProperty("--card-border", t.cardBorder), n.setProperty("--card-ridge", t.cardRidge), n.setProperty("--card-sel", t.cardSel), n.setProperty("--dock", t.dock), n.setProperty("--dock-border", t.dockBorder), n.setProperty("--cta", t.cta), n.setProperty("--cta-border", t.ctaBorder), n.setProperty("--slider-lo", t.sliderLo), n.setProperty("--slider-hi", t.sliderHi), n.setProperty("--slider-empty", t.sliderEmpty), n.setProperty("--swatch", t.swatch), n.setProperty("--mono-top", t.monoTop), n.setProperty("--word-rim", t.wordRim), n.setProperty("--mono-deep", t.monoDeep), n.setProperty("--chrome", t.chrome), t;
}
// node_modules/solid-icons/lib/index.jsx
var om = /* @__PURE__ */ ad("<svg>"), sm = typeof window > "u";
function cm(e, t) {
	var n = om();
	return q(n, [
		() => e.a,
		{
			get color() {
				return t.color || "currentColor";
			},
			get height() {
				return t.size || "1em";
			},
			get width() {
				return t.size || "1em";
			},
			xmlns: "http://www.w3.org/2000/svg",
			get style() {
				return {
					...typeof t.style == "object" ? t.style : {},
					overflow: "visible"
				};
			},
			get innerHTML() {
				return sm ? t.title ? `${e.c}<title>${t.title}</title>` : e.c : void 0;
			}
		},
		t
	], !1), hf(() => (n) => {
		if (!sm && n) {
			if (!e._t) {
				let t = document.createElement("template");
				t.innerHTML = `<svg>${e.c}</svg>`;
				let n = t.content.firstChild, r = document.createDocumentFragment();
				for (; n && n.firstChild;) r.appendChild(n.firstChild);
				e._t = r;
			}
			if (t.title) {
				let e = document.createElementNS("http://www.w3.org/2000/svg", "title");
				e.textContent = t.title, n.appendChild(e);
			}
			n.appendChild(e._t.cloneNode(!0));
		}
	}, n), n;
}
// node_modules/solid-icons/tb/index.js
function lm(e) {
	return cm({
		a: {
			fill: "none",
			stroke: "currentColor",
			"stroke-linecap": "round",
			"stroke-linejoin": "round",
			"stroke-width": "2",
			viewBox: "0 0 24 24"
		},
		c: "<path d=\"M20 11A8.1 8.1 0 0 0 4.5 9M4 5v4h4m-4 4a8.1 8.1 0 0 0 15.5 2m.5 4v-4h-4\"/>"
	}, e);
}
function um(e) {
	return cm({
		a: {
			fill: "none",
			stroke: "currentColor",
			"stroke-linecap": "round",
			"stroke-linejoin": "round",
			"stroke-width": "2",
			viewBox: "0 0 24 24"
		},
		c: "<path d=\"M15 8a5 5 0 0 1 1.912 4.934m-1.377 2.602A5 5 0 0 1 15 16m2.7-11a9 9 0 0 1 2.362 11.086m-1.676 2.299A9 9 0 0 1 17.7 19M9.069 5.054 9.5 4.5A.8.8 0 0 1 11 5v2m0 4v8a.8.8 0 0 1-1.5.5L6 15H4a1 1 0 0 1-1-1v-4a1 1 0 0 1 1-1h2l1.294-1.664M3 3l18 18\"/>"
	}, e);
}
function dm(e) {
	return cm({
		a: {
			fill: "none",
			stroke: "currentColor",
			"stroke-linecap": "round",
			"stroke-linejoin": "round",
			"stroke-width": "2",
			viewBox: "0 0 24 24"
		},
		c: "<path d=\"M15 8a5 5 0 0 1 0 8m2.7-11a9 9 0 0 1 0 14M6 15H4a1 1 0 0 1-1-1v-4a1 1 0 0 1 1-1h2l3.5-4.5A.8.8 0 0 1 11 5v14a.8.8 0 0 1-1.5.5L6 15\"/>"
	}, e);
}
// src/sim/audio.ts
function fm(e) {
	let t = ~e & 255, n = t & 128, r = t >> 4 & 7, i = (((t & 15) << 3) + 132 << r) - 132;
	return (n === 0 ? i : -i) / 32768;
}
function pm(e) {
	if (e.byteLength < 12) return null;
	let t = new DataView(e.buffer, e.byteOffset, e.byteLength), n = (t) => String.fromCharCode(e[t], e[t + 1], e[t + 2], e[t + 3]);
	if (n(0) !== "RIFF" || n(8) !== "WAVE") return null;
	let r = !1, i = 0, a = 0, o = 0, s = 0, c = 0, l = 0, u = 12;
	for (; u + 8 <= e.byteLength;) {
		let d = n(u), f = t.getUint32(u + 4, !0);
		if ((u += 8) + f > e.byteLength) break;
		d === "fmt " && f >= 16 ? (i = t.getUint16(u, !0), a = t.getUint16(u + 2, !0), o = t.getUint32(u + 4, !0), s = t.getUint16(u + 14, !0), r = !0) : d === "data" && (c = u, l = f), u += f + f % 2;
	}
	if (!r || l <= 0 || a < 1 || a > 2 || o <= 0) return null;
	if (i === 1 && s === 16) {
		let e = a * 2, n = Math.floor(l / e), r = new Float32Array(n);
		for (let i = 0; i < n; i++) {
			let n = c + i * e, o = t.getInt16(n, !0);
			if (a === 1) r[i] = o / 32768;
			else {
				let e = t.getInt16(n + 2, !0);
				r[i] = (o + e) / 65536;
			}
		}
		return {
			sampleRate: o,
			pcm: r
		};
	}
	if (i === 7 && s === 8) {
		let t = Math.floor(l / a), n = new Float32Array(t);
		for (let r = 0; r < t; r++) {
			let t = c + r * a, i = fm(e[t]);
			if (a === 1) n[r] = i;
			else {
				let a = fm(e[t + 1]);
				n[r] = (i + a) * .5;
			}
		}
		return {
			sampleRate: o,
			pcm: n
		};
	}
	return null;
}
var mm = {
	title: {
		bpm: 120,
		bass: [
			48,
			0,
			55,
			0,
			48,
			0,
			55,
			0,
			45,
			0,
			52,
			0,
			45,
			0,
			52,
			0,
			41,
			0,
			48,
			0,
			41,
			0,
			48,
			0,
			43,
			0,
			50,
			0,
			43,
			0,
			47,
			0
		],
		lead: [
			72,
			0,
			76,
			0,
			79,
			0,
			76,
			0,
			72,
			0,
			76,
			0,
			81,
			0,
			79,
			0,
			77,
			0,
			76,
			0,
			74,
			0,
			72,
			0,
			74,
			0,
			0,
			0,
			71,
			0,
			0,
			0
		]
	},
	climb: {
		bpm: 140,
		bass: [
			45,
			0,
			45,
			0,
			52,
			0,
			45,
			0,
			43,
			0,
			43,
			0,
			50,
			0,
			43,
			0,
			41,
			0,
			41,
			0,
			48,
			0,
			41,
			0,
			40,
			0,
			40,
			0,
			47,
			0,
			44,
			0
		],
		lead: [
			69,
			0,
			72,
			0,
			76,
			0,
			74,
			72,
			71,
			0,
			67,
			0,
			71,
			74,
			0,
			0,
			69,
			0,
			72,
			0,
			77,
			0,
			76,
			74,
			72,
			0,
			71,
			0,
			68,
			0,
			0,
			0
		]
	},
	boss: {
		bpm: 170,
		bass: [
			38,
			38,
			50,
			38,
			38,
			50,
			38,
			50,
			36,
			36,
			48,
			36,
			36,
			48,
			36,
			48,
			34,
			34,
			46,
			34,
			34,
			46,
			34,
			46,
			33,
			33,
			45,
			33,
			40,
			40,
			45,
			44
		],
		lead: [
			62,
			0,
			65,
			0,
			69,
			0,
			68,
			69,
			0,
			0,
			67,
			65,
			64,
			0,
			0,
			0,
			62,
			0,
			65,
			0,
			70,
			0,
			69,
			67,
			65,
			0,
			64,
			0,
			61,
			0,
			0,
			0
		],
		hihat_step: 2
	},
	win: {
		bpm: 132,
		bass: [
			48,
			0,
			55,
			0,
			48,
			0,
			55,
			0,
			53,
			0,
			60,
			0,
			53,
			0,
			60,
			0,
			55,
			0,
			62,
			0,
			55,
			0,
			62,
			0,
			48,
			0,
			55,
			0,
			48,
			0,
			0,
			0
		],
		lead: [
			72,
			76,
			79,
			84,
			0,
			79,
			84,
			0,
			77,
			81,
			84,
			89,
			0,
			84,
			89,
			0,
			79,
			83,
			86,
			91,
			0,
			86,
			91,
			0,
			84,
			0,
			84,
			0,
			84,
			0,
			0,
			0
		]
	},
	hub: {
		bpm: 122,
		bass: [
			48,
			0,
			55,
			0,
			48,
			0,
			55,
			0,
			53,
			0,
			60,
			0,
			55,
			0,
			62,
			0,
			48,
			0,
			55,
			0,
			48,
			0,
			55,
			0,
			50,
			0,
			57,
			0,
			55,
			0,
			0,
			0
		],
		lead: [
			72,
			76,
			79,
			0,
			84,
			0,
			79,
			0,
			77,
			81,
			84,
			0,
			79,
			0,
			0,
			0,
			72,
			76,
			79,
			0,
			84,
			0,
			86,
			0,
			84,
			0,
			0,
			0,
			79,
			0,
			0,
			0
		]
	}
}, hm = [
	[
		72,
		74,
		76,
		79,
		76
	],
	[
		79,
		77,
		76,
		74,
		72,
		74
	],
	[
		67,
		72,
		74,
		76,
		74,
		72
	],
	[
		76,
		76,
		79,
		81,
		79,
		76
	],
	[
		72,
		79,
		77,
		76,
		72
	]
];
function gm(e) {
	return 440 * 2 ** ((e - 69) / 12);
}
function _m(e) {
	switch ((e || "").toLowerCase().trim()) {
		case "triangle": return "triangle";
		case "sawtooth":
		case "saw": return "sawtooth";
		case "sine": return "sine";
		default: return "square";
	}
}
var eh = class {
	constructor() {
		A(this, "ctx", null), A(this, "master", null), A(this, "noiseBuf", null), A(this, "muted", !1), A(this, "userMuted", !1), A(this, "track", "none"), A(this, "step", 0), A(this, "nextNoteTime", 0), A(this, "timerId", null), A(this, "lastPlay", /* @__PURE__ */ new Map()), A(this, "customSongs", /* @__PURE__ */ new Map()), A(this, "customSFX", /* @__PURE__ */ new Map()), A(this, "assetFiles", /* @__PURE__ */ new Map()), A(this, "decodedWavs", /* @__PURE__ */ new Map()), A(this, "audioBuffers", /* @__PURE__ */ new Map()), A(this, "customSamples", /* @__PURE__ */ new Map()), A(this, "activeExclusiveSources", /* @__PURE__ */ new Set()), A(this, "userUnlocked", !1), A(this, "labOsc1", null), A(this, "labOsc2", null), A(this, "labGain1", null), A(this, "labGain2", null), A(this, "labDelay2", null), A(this, "labMaster", null), A(this, "labSpec", null), A(this, "engNode", null), A(this, "engSpec", null), A(this, "engDsp", null);
	}
	ensureContext() {
		if (typeof window > "u") return null;
		let e = window.AudioContext || window.webkitAudioContext;
		if (!e) return null;
		if (!this.ctx) {
			this.ctx = new e(), this.master = this.ctx.createGain(), this.master.gain.value = this.effectiveMuted() ? 0 : .75, this.master.connect(this.ctx.destination);
			let t = this.ctx.sampleRate, n = this.ctx.createBuffer(1, t, t), r = n.getChannelData(0), i = 0;
			for (let e = 0; e < t; e++) e % 4 == 0 && (i = Math.random() * 2 - 1), r[e] = i;
			this.noiseBuf = n;
		}
		return this.ctx;
	}
	unlock() {
		this.userUnlocked = !0;
		let e = this.ensureContext();
		e && (e.state === "suspended" && e.resume(), this.labSpec?.enabled && this.applySynthLab(this.labSpec), this.engSpec?.enabled && this.applyEngineSynth(this.engSpec));
	}
	isUnlocked() {
		return this.userUnlocked || this.ctx !== null && this.ctx.state === "running";
	}
	setAssetFiles(e) {
		this.assetFiles = e, this.decodedWavs.clear(), this.audioBuffers.clear();
	}
	setGameMuted(e) {
		this.muted = e, this.syncMasterGain();
	}
	setUserMuted(e) {
		this.userMuted = e, this.syncMasterGain();
	}
	isUserMuted() {
		return this.userMuted;
	}
	effectiveMuted() {
		return this.muted || this.userMuted;
	}
	syncMasterGain() {
		this.ctx && this.master && this.master.gain.setTargetAtTime(this.effectiveMuted() ? 0 : .75, this.ctx.currentTime, .015);
	}
	reset() {
		this.customSongs.clear(), this.customSFX.clear(), this.customSamples.clear(), this.lastPlay.clear(), this.stopExclusiveSamples(), this.setTrack("none"), this.stopSynthLab(), this.stopEngineSynth();
	}
	close() {
		this.reset(), this.timerId !== null && (window.clearInterval(this.timerId), this.timerId = null), this.ctx && (this.ctx.close(), this.ctx = null, this.master = null, this.noiseBuf = null, this.audioBuffers.clear());
	}
	registerBank(e) {
		if (e) {
			if (e.songs) for (let [t, n] of Object.entries(e.songs)) t && t !== "none" && this.customSongs.set(t, n);
			if (e.sfx) for (let [t, n] of Object.entries(e.sfx)) t && Array.isArray(n) && n.length > 0 && this.customSFX.set(t, n);
			if (e.samples) for (let [t, n] of Object.entries(e.samples)) {
				if (!t || !n?.path) continue;
				let e = n.path.replace(/^\.\//, "").trim(), r = Math.max(0, (n.start_ms ?? 0) / 1e3), i = (n.end_ms ?? 0) / 1e3, a = i > r ? i - r : 0, o = Math.min(1.5, n.gain && n.gain > 0 ? n.gain : .95);
				this.customSamples.set(t, {
					path: e,
					startSec: r,
					durSec: a,
					gain: o,
					exclusive: !!n.exclusive
				}), this.ensureDecodedWav(e);
			}
			e.synth_lab && (this.labSpec = e.synth_lab, this.applySynthLab(e.synth_lab)), e.engine_synth && (this.engSpec = e.engine_synth, this.applyEngineSynth(e.engine_synth));
		}
	}
	setTrack(e) {
		let t = e || "none";
		if (t === this.track || (this.track = t, this.step = 0, this.timerId !== null && (window.clearInterval(this.timerId), this.timerId = null), t === "none")) return;
		let n = this.ensureContext();
		n && (this.nextNoteTime = n.currentTime + .04), this.timerId = window.setInterval(() => this.pumpMusic(), 45);
	}
	pumpMusic() {
		if (!this.ctx || !this.master || this.ctx.state !== "running" || this.track === "none") return;
		let e = this.customSongs.get(this.track) ?? mm[this.track];
		if (!e) return;
		let t = e.lead ?? [], n = e.bass ?? [];
		if (t.length === 0 && n.length === 0) return;
		let r = 60 / (e.bpm > 0 ? e.bpm : 120) / 2, i = this.ctx.currentTime + .14;
		for (this.nextNoteTime < this.ctx.currentTime - r && (this.nextNoteTime = this.ctx.currentTime + .02); this.nextNoteTime < i;) {
			let i = this.nextNoteTime;
			if (t.length > 0) {
				let e = t[this.step % t.length];
				e > 0 && this.scheduleNote(gm(e), r * .88, "square", .025, i);
			}
			if (n.length > 0) {
				let e = n[this.step % n.length];
				e > 0 && this.scheduleNote(gm(e), r * .92, "triangle", .06, i);
			}
			e.hihat_step && e.hihat_step > 0 && this.step % e.hihat_step === 0 && this.scheduleNoise(.04, .025, 6e3, 0, i), this.nextNoteTime += r, this.step++;
		}
	}
	play(e) {
		if (!e || this.effectiveMuted()) return;
		let t = this.ensureContext();
		if (!t) return;
		if (t.state !== "running") {
			if (!this.userUnlocked) return;
			t.resume();
		}
		let n = t.currentTime, r = this.lastPlay.get(e);
		if (r !== void 0 && n - r < .045) return;
		this.lastPlay.set(e, n);
		let i = this.customSamples.get(e);
		if (i) {
			this.playSample(i, n);
			return;
		}
		let a = this.customSFX.get(e);
		if (a) this.playCustomSFX(a, n);
		else if (e.startsWith("voice_")) this.playVoice(e.slice(6), n);
		else switch (e) {
			case "jump":
				this.scheduleTone(300, .12, "square", .06, 620, n);
				break;
			case "djump":
				this.scheduleTone(480, .14, "square", .06, 980, n);
				break;
			case "punch":
				this.scheduleNoise(.08, .3, 1400, 300, n);
				break;
			case "swish":
				this.scheduleNoise(.12, .2, 3500, 700, n);
				break;
			case "sword":
				this.scheduleTone(900, .18, "square", .06, 1900, n), this.scheduleNoise(.12, .12, 5e3, 1500, n);
				break;
			case "gun":
				this.scheduleNoise(.05, .2, 2600, 500, n), this.scheduleTone(170, .04, "square", .05, 80, n);
				break;
			case "rocket":
				this.scheduleNoise(.35, .22, 500, 2200, n);
				break;
			case "boom":
				this.scheduleNoise(.7, .5, 900, 60, n), this.scheduleTone(90, .45, "triangle", .35, 30, n);
				break;
			case "fart":
				this.scheduleTone(90 + Math.random() * 40, .8, "square", .1, 45 + Math.random() * 15, n), this.scheduleNoise(.6, .05, 400, 150, n);
				break;
			case "laser":
				this.scheduleTone(1500, .2, "square", .05, 180, n);
				break;
			case "hurt":
				this.scheduleTone(240, .18, "square", .1, 110, n);
				break;
			case "coin":
				this.scheduleTone(988, .07, "square", .05, 0, n), this.scheduleTone(1319, .14, "square", .05, 0, n + .07);
				break;
			case "diamond":
				this.scheduleSeq([
					84,
					88,
					91,
					96
				], .12, "square", .05, .05, n);
				break;
			case "heart":
				this.scheduleSeq([
					72,
					76,
					79,
					84
				], .12, "triangle", .12, .06, n);
				break;
			case "pickup":
				this.scheduleSeq([
					67,
					72,
					76,
					79
				], .1, "square", .07, .05, n);
				break;
			case "enemyDie":
				this.scheduleNoise(.2, .2, 2e3, 200, n), this.scheduleTone(500, .2, "square", .06, 120, n);
				break;
			case "ko":
				this.scheduleSeq([
					69,
					66,
					63,
					57
				], .18, "square", .08, .12, n);
				break;
			case "roar":
				this.scheduleNoise(1.2, .4, 350, 90, n), this.scheduleTone(80, 1.1, "sawtooth", .12, 45, n);
				break;
			case "clear":
				this.scheduleSeq([
					72,
					76,
					79,
					84,
					79,
					84
				], .22, "square", .07, .11, n);
				break;
			case "breath":
				this.scheduleNoise(1.6, .25, 1200, 300, n);
				break;
			case "freeze":
				this.scheduleTone(1800, .3, "triangle", .05, 2600, n);
				break;
			case "zap":
				this.scheduleTone(220, 1.4, "sawtooth", .05, 160, n), this.scheduleTone(330, 1.4, "square", .03, 240, n);
				break;
			case "stomp":
				this.scheduleTone(90, .3, "triangle", .35, 35, n), this.scheduleNoise(.3, .3, 500, 80, n);
				break;
			case "select":
				this.scheduleTone(660, .08, "square", .07, 0, n), this.scheduleTone(990, .1, "square", .07, 0, n + .08);
				break;
			case "ui_launch":
				this.scheduleSeq([
					72,
					76,
					79,
					84
				], .085, "triangle", .13, .055, n), this.scheduleTone(1046.5, .16, "square", .04, 0, n + .165);
				break;
			case "shoot":
				this.scheduleTone(600, .12, "square", .05, 300, n);
				break;
			case "crumble":
				this.scheduleNoise(.4, .15, 800, 200, n);
				break;
			case "cash":
				this.scheduleTone(1568, .06, "square", .05, 0, n), this.scheduleTone(2093, .18, "square", .05, 0, n + .06), this.scheduleNoise(.08, .1, 6e3, 2e3, n);
				break;
			case "jet":
				this.scheduleNoise(2.2, .18, 400, 2500, n), this.scheduleTone(220, 2.2, "sawtooth", .025, 110, n);
				break;
			case "win":
				this.scheduleSeq([
					72,
					76,
					79,
					84,
					88,
					91,
					96
				], .3, "square", .08, .13, n);
				break;
			case "click": this.scheduleTone(620, .04, "square", .09, 740, n);
		}
	}
	playVoice(e, t) {
		switch (e) {
			case "goblin":
				[
					0,
					.1,
					.2
				].forEach((e, n) => this.scheduleTone(760 - n * 60, .07, "square", .07, 980 - n * 80, t + e));
				break;
			case "fairy":
				this.scheduleSeq([
					96,
					100,
					103,
					108,
					103,
					108,
					112
				], .08, "triangle", .07, .04, t), this.scheduleNoise(.4, .03, 9e3, 5e3, t);
				break;
			case "popstar":
				hm[Math.floor(Math.random() * hm.length)].forEach((e, n) => this.scheduleTone(gm(e), .16, "triangle", .12, 0, t + n * .15));
				break;
			case "dino":
				this.scheduleTone(300, .55, "sawtooth", .14, 110, t), this.scheduleNoise(.5, .15, 900, 200, t);
				break;
			case "tree":
				this.scheduleTone(75, .7, "sawtooth", .16, 58, t), this.scheduleTone(60, .4, "sawtooth", .12, 50, t + .45);
				break;
			case "pie":
				this.scheduleNoise(.3, .45, 2500, 200, t), this.scheduleTone(140, .15, "triangle", .3, 40, t);
				break;
			case "dog":
				[0, .24].forEach((e) => {
					this.scheduleTone(430, .14, "square", .09, 170, t + e), this.scheduleNoise(.1, .15, 1500, 400, t + e);
				});
				break;
			case "block":
				[0, .16].forEach((e, n) => {
					this.scheduleTone(230 - n * 40, .12, "triangle", .35, 60, t + e), this.scheduleNoise(.03, .25, 5e3, 0, t + e);
				});
				break;
			case "poopy":
				this.play("fart");
				break;
			case "ghost":
				this.scheduleTone(280, .5, "sine", .12, 520, t), this.scheduleTone(520, .7, "sine", .12, 240, t + .45);
				break;
			case "beer":
				this.scheduleTone(110, .6, "sawtooth", .2, 80, t), this.scheduleNoise(.5, .06, 600, 200, t);
				break;
			case "spider": [0, .14].forEach((e) => {
				this.scheduleNoise(.1, .2, 9e3, 1200, t + e), this.scheduleTone(1900, .08, "triangle", .06, 800, t + e);
			});
		}
	}
	ensureDecodedWav(e) {
		let t = this.decodedWavs.get(e);
		if (t) return t;
		let n = this.assetFiles.get(e);
		if (!n) return null;
		let r = pm(n);
		return r && this.decodedWavs.set(e, r), r;
	}
	getAudioBufferForSample(e) {
		if (!this.ctx) return null;
		let t = this.audioBuffers.get(e);
		if (t) return t;
		let n = this.ensureDecodedWav(e);
		if (!n || n.pcm.length === 0) return null;
		let r = this.ctx.createBuffer(1, n.pcm.length, n.sampleRate);
		return r.getChannelData(0).set(n.pcm), this.audioBuffers.set(e, r), r;
	}
	stopExclusiveSamples() {
		for (let e of this.activeExclusiveSources) {
			try {
				e.stop();
			} catch {}
			e.disconnect();
		}
		this.activeExclusiveSources.clear();
	}
	playSample(e, t) {
		if (!this.ctx || !this.master) return;
		let n = this.getAudioBufferForSample(e.path);
		if (!n) return;
		e.exclusive && this.stopExclusiveSamples();
		let r = Math.max(0, Math.min(e.startSec, n.duration)), i = Math.max(0, n.duration - r), a = e.durSec > 0 ? Math.min(e.durSec, i) : i;
		if (a <= .001) return;
		let o = this.ctx.createBufferSource();
		o.buffer = n;
		let s = this.ctx.createGain();
		s.gain.setValueAtTime(e.gain, t), o.connect(s), s.connect(this.master), e.exclusive ? (this.activeExclusiveSources.add(o), o.onended = () => {
			this.activeExclusiveSources.delete(o), o.disconnect(), s.disconnect();
		}) : o.onended = () => {
			o.disconnect(), s.disconnect();
		}, o.start(t, r, a);
	}
	playCustomSFX(e, t) {
		for (let n of e) {
			let e = n.dur && n.dur > 0 ? n.dur : .1, r = n.vol && n.vol > 0 ? n.vol : .12, i = Math.max(0, n.delay ?? 0);
			if ((n.wave || "").toLowerCase() === "noise") {
				this.scheduleNoise(e, r, n.freq0 && n.freq0 > 0 ? n.freq0 : 4e3, n.freq1 ?? 0, t + i);
				continue;
			}
			let a = _m(n.wave);
			n.notes && n.notes.length > 0 ? this.scheduleSeq(n.notes, e, a, r, Math.max(0, n.gap ?? 0), t + i) : this.scheduleTone(n.freq0 && n.freq0 > 0 ? n.freq0 : 440, e, a, r, n.freq1 ?? 0, t + i);
		}
	}
	scheduleNote(e, t, n, r, i) {
		if (!this.ctx || !this.master) return;
		let a = this.ctx.createOscillator(), o = this.ctx.createGain();
		a.type = n, a.frequency.setValueAtTime(Math.max(20, e), i), o.gain.setValueAtTime(1e-4, i), o.gain.linearRampToValueAtTime(r, i + Math.min(.008, t * .2)), o.gain.exponentialRampToValueAtTime(1e-4, i + t), a.connect(o), o.connect(this.master), a.start(i), a.stop(i + t + .01);
	}
	scheduleTone(e, t, n, r, i, a) {
		if (!this.ctx || !this.master) return;
		let o = this.ctx.createOscillator(), s = this.ctx.createGain();
		o.type = n, o.frequency.setValueAtTime(Math.max(20, e), a), i > 0 && o.frequency.exponentialRampToValueAtTime(Math.max(20, i), a + t), s.gain.setValueAtTime(Math.max(1e-4, r), a), s.gain.exponentialRampToValueAtTime(1e-4, a + t), o.connect(s), s.connect(this.master), o.start(a), o.stop(a + t + .01);
	}
	scheduleSeq(e, t, n, r, i, a) {
		e.forEach((e, o) => {
			e > 0 && this.scheduleTone(gm(e), t, n, r, 0, a + o * i);
		});
	}
	scheduleNoise(e, t, n, r, i) {
		if (!this.ctx || !this.master || !this.noiseBuf) return;
		let a = this.ctx.createBufferSource();
		a.buffer = this.noiseBuf, a.loop = !0;
		let o = this.ctx.createBiquadFilter();
		o.type = "lowpass", o.frequency.setValueAtTime(Math.max(40, n), i), r > 0 && o.frequency.exponentialRampToValueAtTime(Math.max(40, r), i + e);
		let s = this.ctx.createGain();
		s.gain.setValueAtTime(Math.max(1e-4, t), i), s.gain.exponentialRampToValueAtTime(1e-4, i + e), a.connect(o), o.connect(s), s.connect(this.master), a.start(i), a.stop(i + e + .01);
	}
	applySynthLab(e) {
		if (!e.enabled) {
			this.labMaster && this.ctx && this.labMaster.gain.setTargetAtTime(0, this.ctx.currentTime, .01);
			return;
		}
		let t = this.ensureContext();
		if (!t || !this.master || t.state !== "running") return;
		if (!this.labOsc1 || !this.labOsc2 || !this.labGain1 || !this.labGain2 || !this.labDelay2 || !this.labMaster) {
			this.labMaster = t.createGain(), this.labMaster.gain.value = 0, this.labMaster.connect(this.master), this.labOsc1 = t.createOscillator(), this.labGain1 = t.createGain(), this.labGain1.gain.value = .5, this.labOsc1.connect(this.labGain1), this.labGain1.connect(this.labMaster), this.labOsc2 = t.createOscillator(), this.labDelay2 = t.createDelay(.1), this.labGain2 = t.createGain(), this.labGain2.gain.value = .5, this.labOsc2.connect(this.labDelay2), this.labDelay2.connect(this.labGain2), this.labGain2.connect(this.labMaster);
			let e = t.currentTime + .01;
			this.labOsc1.start(e), this.labOsc2.start(e);
		}
		let n = t.currentTime, r = Math.max(40, Math.min(2e3, e.freq1 || 220)), i = Math.max(40, Math.min(2e3, e.freq2 || r)), a = ((e.phase2 ?? 0) % 360 + 360) % 360 / 360, o = Math.min(.095, a / i), s = (e.op || "").toLowerCase().trim() === "sub", c = Math.min(.6, e.gain && e.gain > 0 ? e.gain : .34);
		this.labOsc1.type = _m(e.wave1), this.labOsc2.type = _m(e.wave2), this.labOsc1.frequency.setTargetAtTime(r, n, .008), this.labOsc2.frequency.setTargetAtTime(i, n, .008), this.labDelay2.delayTime.setTargetAtTime(o, n, .008), this.labGain2.gain.setTargetAtTime(s ? -.5 : .5, n, .008), this.labMaster.gain.setTargetAtTime(c, n, .012);
	}
	stopSynthLab() {
		this.labSpec = null;
		try {
			this.labOsc1?.stop(), this.labOsc2?.stop();
		} catch {}
		this.labOsc1?.disconnect(), this.labOsc2?.disconnect(), this.labGain1?.disconnect(), this.labGain2?.disconnect(), this.labDelay2?.disconnect(), this.labMaster?.disconnect(), this.labOsc1 = null, this.labOsc2 = null, this.labGain1 = null, this.labGain2 = null, this.labDelay2 = null, this.labMaster = null;
	}
	applyEngineSynth(e) {
		if (this.engDsp || (this.engDsp = new th()), this.engDsp.configure(e), !e.enabled) return;
		let t = this.ensureContext();
		if (t && this.master && t.state === "running" && !this.engNode) {
			let e = t.createScriptProcessor(1024, 0, 1), n = this.engDsp, r = t.sampleRate;
			e.onaudioprocess = (e) => {
				let t = e.outputBuffer.getChannelData(0);
				n.render(t, r);
			}, e.connect(this.master), this.engNode = e;
		}
	}
	stopEngineSynth() {
		this.engSpec = null, this.engNode && (this.engNode.onaudioprocess = null, this.engNode.disconnect(), this.engNode = null), this.engDsp = null;
	}
};
function X(e, t, n, r, i) {
	let a = 2 * Math.sin(Math.PI * Math.min(n, 9e3) * i);
	a > .85 && (a = .85);
	let o = 1 / Math.max(r, .5);
	e.low += a * e.band;
	let s = t - e.low - o * e.band;
	return e.band += a * s, [e.low, e.band];
}
function Z(e) {
	let t = e - Math.floor(e);
	return t < 0 ? t + 1 : t;
}
function Q(e, t, n) {
	let r = 1 - Math.exp(-e * t * 5.5), i = Math.exp(-e * t), a = .68 + .32 * Math.sin(e * n * 2 * Math.PI);
	return r * i * a;
}
var th = class {
	constructor() {
		A(this, "enabled", !1), A(this, "kind", "i4"), A(this, "targetRPM", 850), A(this, "curRPM", 850), A(this, "targetThr", 0), A(this, "curThr", 0), A(this, "targetBoost", 0), A(this, "curBoost", 0), A(this, "targetBOV", 0), A(this, "curBOV", 0), A(this, "targetPop", 0), A(this, "curPop", 0), A(this, "limiter", !1), A(this, "cranking", !1), A(this, "gainTarget", 0), A(this, "gainCur", 0), A(this, "crankPhase", 0), A(this, "turboPhase", 0), A(this, "mgukPhase", 0), A(this, "bovLfoPhase", 0), A(this, "limPhase", 0), A(this, "crankLfo", 0), A(this, "popEnv", 0), A(this, "popCooldown", 0), A(this, "rngState", 0x5eed1234), A(this, "bankL", {
			low: 0,
			band: 0
		}), A(this, "bankR", {
			low: 0,
			band: 0
		}), A(this, "formant", {
			low: 0,
			band: 0
		}), A(this, "intakeSVF", {
			low: 0,
			band: 0
		}), A(this, "bovSVF", {
			low: 0,
			band: 0
		}), A(this, "popSVF", {
			low: 0,
			band: 0
		}), A(this, "dcPrevIn", 0), A(this, "dcState", 0);
	}
	configure(e) {
		this.enabled = !!e.enabled;
		let t = (e.engine || "i4").toLowerCase().trim();
		if (this.kind = t === "boxer" || t === "wrx" || t === "sti" || t === "flat4" ? "boxer" : t === "v6" ? "v6" : t === "v8" ? "v8" : t === "f1" || t === "v6t" || t === "f1v6t" ? "f1" : "i4", !this.enabled) {
			this.gainTarget = 0;
			return;
		}
		let n = Math.max(0, Math.min(16e3, e.rpm ?? 850));
		this.targetRPM = n, this.curRPM <= 0 && n > 0 && (this.curRPM = n), this.targetThr = Math.max(0, Math.min(1, e.throttle ?? 0)), this.targetBoost = Math.max(0, Math.min(1, e.boost ?? 0)), this.targetBOV = Math.max(0, Math.min(1, e.bov ?? 0)), this.targetPop = Math.max(0, Math.min(1, e.pop ?? 0)), this.limiter = !!e.limiter, this.cranking = !!e.cranking;
		let r = e.gain && e.gain > 0 ? e.gain : .48;
		this.gainTarget = Math.min(.75, r);
	}
	nextRand() {
		let e = this.rngState || 324508639;
		return e ^= e << 13 >>> 0, e ^= e >>> 17, e ^= e << 5 >>> 0, this.rngState = e >>> 0, (this.rngState & 65535) / 65535;
	}
	render(e, t) {
		let n = 1 / Math.max(8e3, t), r = n / .006, i = 1 - Math.exp(-n / .014), a = 1 - Math.exp(-n / .008);
		if (!this.enabled && this.gainCur <= 0) e.fill(0);
		else for (let t = 0; t < e.length; t++) {
			if (this.gainCur < this.gainTarget ? this.gainCur = Math.min(this.gainTarget, this.gainCur + r) : this.gainCur > this.gainTarget && (this.gainCur = Math.max(this.gainTarget, this.gainCur - r)), this.gainCur <= 0) {
				e[t] = 0;
				continue;
			}
			this.curRPM += (this.targetRPM - this.curRPM) * i, this.curThr += (this.targetThr - this.curThr) * i, this.curBoost += (this.targetBoost - this.curBoost) * i, this.curBOV += (this.targetBOV - this.curBOV) * a, this.curPop += (this.targetPop - this.curPop) * i;
			let o = this.nextRand() * 2 - 1;
			if (this.cranking) {
				this.crankLfo = Z(this.crankLfo + 4.8 * n);
				let r = .55 + .45 * Math.sin(this.crankLfo * 2 * Math.PI);
				this.turboPhase = Z(this.turboPhase + (215 + 35 * r) * n), this.crankPhase = Z(this.crankPhase + (48 + 12 * r) * n);
				let i = Math.sin(this.turboPhase * 2 * Math.PI) * .22 + (2 * this.turboPhase - 1) * .1, a = Math.sin(this.crankPhase * 2 * Math.PI) * r * .35, [, s] = X(this.intakeSVF, o, 720, 1.4, n);
				e[t] = Math.tanh((i + a + s * .14) * 1.6) * .85 * this.gainCur;
				continue;
			}
			let s = Math.max(0, this.curRPM);
			if (s < 120) {
				e[t] = 0;
				continue;
			}
			this.crankPhase = Z(this.crankPhase + s / 120 * n);
			let c = this.curThr, l = Math.max(0, Math.min(1, (s - 650) / 7850)), u = 1;
			this.limiter ? (this.limPhase = Z(this.limPhase + (this.kind === "f1" ? 22 : 15.5) * n), this.limPhase > .48 && (u = .08)) : this.limPhase = 0;
			let d = 0, f = 0;
			if (this.kind === "i4") {
				let e = 10 + c * 6 + l * 4, t = 6 + c * 4, r = (+Q(Z(this.crankPhase), e, t) + Q(Z(this.crankPhase - .25), e, t) * .96 + Q(Z(this.crankPhase - .5), e, t) * 1.03 + Q(Z(this.crankPhase - .75), e, t) * .97 - .55) * u, i = Math.max(0, Math.min(1, (s - 5400) / 1300)), a = Math.sin(this.crankPhase * 8 * Math.PI) * .22 + Math.sin(this.crankPhase * 16 * Math.PI) * (.12 + .24 * i) * c;
				r += a * u;
				let p = 185 + s * .085 + c * 140 + i * 260, [m, h] = X(this.bankL, r, p, 1.8 + i * .9, n), [, g] = X(this.formant, r, 520 + s * .14 + i * 380, 2.2, n);
				d = m * .62 + h * (.55 + c * .35) + g * (.24 + i * .42) * c;
				let [, _] = X(this.intakeSVF, o + a * .5, 900 + s * .22, 1.5, n);
				f = _ * (.06 + c * .22 + i * c * .2);
			} else if (this.kind === "boxer") {
				let e = 8.5 + c * 5 + l * 2.5, t = 4.5 + c * 3, r = (Q(Z(this.crankPhase), e, t) * 1.12 + Q(Z(this.crankPhase - .25), e, t) * 1.06 - .3) * u, i = (Q(Z(this.crankPhase - .58), e * .92, t * .88) * .98 + Q(Z(this.crankPhase - .83), e * .92, t * .88) * .94 - .28) * u, a = Math.sin(this.crankPhase * 2 * Math.PI) * .24 + Math.sin(this.crankPhase * 4 * Math.PI) * .18, [p, m] = X(this.bankR, r + a * .4, 150 + s * .055 + c * 95, 1.7, n), [h, g] = X(this.bankL, i - a * .2, 118 + s * .045 + c * 70, 1.9, n), [, _] = X(this.formant, r + i, 280 + s * .08 + c * 150, 2, n);
				d = (p + h) * .56 + (m + g) * (.44 + c * .3) + _ * (.2 + c * .26);
				let v = this.curBoost;
				if (v > .01) {
					this.turboPhase = Z(this.turboPhase + (1150 + v * 3750) * n);
					let e = Math.sin(this.turboPhase * 2 * Math.PI) * .75 + Math.sin(this.turboPhase * 4 * Math.PI) * .25, [, t] = X(this.intakeSVF, o, 1700 + v * 2100, 1.8, n);
					f += (e * .18 + t * .22) * v ** 1.15;
				}
				if (this.curBOV > .01) {
					this.bovLfoPhase = Z(this.bovLfoPhase + (16 + this.curBOV * 7) * n);
					let e = .42 + .58 * Math.max(0, Math.sin(this.bovLfoPhase * 2 * Math.PI)), [, t] = X(this.bovSVF, o, 950 + this.curBOV * 2200, 2.6, n);
					f += t * this.curBOV * e * .78;
				}
			} else if (this.kind === "v6") {
				let e = 11.5 + c * 5.5 + l * 3.5, t = 7 + c * 3.5, r = [
					1.02,
					.96,
					1.03,
					.97,
					1.01,
					.98
				], i = 0;
				for (let n = 0; n < 6; n++) i += Q(Z(this.crankPhase - n / 6), e, t) * r[n];
				let a = Math.sin(this.crankPhase * 6 * Math.PI) * .26 + Math.sin(this.crankPhase * 12 * Math.PI) * (.18 + .18 * c) + Math.sin(this.crankPhase * 18 * Math.PI) * .11 * c, p = (i - .72 + a) * u, [m, h] = X(this.bankL, p, 210 + s * .095 + c * 130, 2.3, n), [, g] = X(this.formant, p, 480 + s * .16 + c * 220, 2.8, n);
				d = m * .52 + h * (.52 + c * .36) + g * (.34 + c * .34);
				let [, _] = X(this.intakeSVF, o + a * .35, 800 + s * .18, 1.6, n);
				f = _ * (.05 + c * .18);
			} else if (this.kind === "v8") {
				let e = 9 + c * 5.5 + l * 3, t = 4 + c * 3.2, r = [
					0,
					.375,
					.625,
					.875
				], i = [
					.125,
					.25,
					.5,
					.75
				], a = 0, p = 0;
				for (let n = 0; n < 4; n++) a += Q(Z(this.crankPhase - r[n]), e, t), p += Q(Z(this.crankPhase - i[n]), e * .95, t * 1.06);
				a = (a - .55) * u, p = (p - .55) * u;
				let m = Math.sin(this.crankPhase * 2 * Math.PI) * .22 + Math.sin(this.crankPhase * 4 * Math.PI) * .2 + Math.sin(this.crankPhase * 8 * Math.PI) * (.15 + .15 * c), [h, g] = X(this.bankL, a * 1.12 + m * .35, 115 + s * .052 + c * 110, 1.9, n), [_, v] = X(this.bankR, p * .86 - m * .18, 148 + s * .064 + c * 140, 1.7, n), [, y] = X(this.formant, a + p * .75, 290 + s * .095 + c * 200, 2, n);
				d = (h + _) * .62 + (g + v) * (.46 + c * .36) + y * (.22 + c * .32);
				let [, b] = X(this.intakeSVF, o + m * .4, 520 + s * .14, 1.4, n);
				f = b * (.06 + c * .26);
			} else {
				let e = Math.max(0, Math.min(1, (s - 2600) / 12400)), t = 14 + c * 7 + e * 6, r = 9 + c * 4.5, i = [
					1.02,
					.98,
					1.01,
					.99,
					1.03,
					.97
				], a = 0;
				for (let e = 0; e < 6; e++) a += Q(Z(this.crankPhase - e / 6), t, r) * i[e];
				let l = Math.sin(this.crankPhase * 6 * Math.PI) * .3 + Math.sin(this.crankPhase * 12 * Math.PI) * (.24 + .2 * c) + Math.sin(this.crankPhase * 18 * Math.PI) * (.12 + .18 * e) * c, p = (a - .68 + l) * u, [m, h] = X(this.bankL, p, 320 + s * .12 + c * 220, 2.6, n), [, g] = X(this.formant, p, 760 + s * .19 + c * 360, 3, n);
				d = m * .36 + h * (.56 + c * .36) + g * (.42 + c * .38);
				let _ = this.curBoost;
				if (_ > .01) {
					this.turboPhase = Z(this.turboPhase + (1950 + _ * 4200) * n);
					let e = Math.sin(this.turboPhase * 2 * Math.PI) * .78 + Math.sin(this.turboPhase * 4 * Math.PI) * .22, [, t] = X(this.intakeSVF, o, 2400 + _ * 2600, 2, n);
					f += (e * .16 + t * .16) * _ ** 1.1;
				}
				this.mgukPhase = Z(this.mgukPhase + (680 + s * .175 + _ * 320) * n);
				let v = Math.sin(this.mgukPhase * 2 * Math.PI) * .72 + Math.sin(this.mgukPhase * 6 * Math.PI) * .28, y = c * (.35 + .65 * _), b = (1 - c) * e * .55;
				if (f += v * (y * .24 + b * .18), this.curBOV > .01) {
					this.bovLfoPhase = Z(this.bovLfoPhase + 24 * n);
					let e = .5 + .5 * Math.max(0, Math.sin(this.bovLfoPhase * 2 * Math.PI)), [, t] = X(this.bovSVF, o, 1800 + this.curBOV * 2600, 3, n);
					f += t * this.curBOV * e * .52;
				}
			}
			let p = 0;
			if (this.popCooldown > 0 && (this.popCooldown -= n), (this.curPop > .05 || this.limiter && this.limPhase < .06) && this.popCooldown <= 0) {
				let e = (this.curPop * 14 + 2) * n;
				this.nextRand() < e && (this.popEnv = .65 + .35 * this.nextRand(), this.popCooldown = .045 + .075 * this.nextRand());
			}
			if (this.popEnv > .001) {
				this.popEnv *= Math.exp(-n / .018);
				let [, e] = X(this.popSVF, o * this.popEnv * 2.2, 340 + this.popEnv * 480, 1.6, n);
				p = e * .95;
			}
			let m = .58 + c * .52 + l * .24, h = (d * m + f + p) * 1.15, g = Math.tanh(h * (1.25 + c * .55));
			this.dcState = g - this.dcPrevIn + .996 * this.dcState, this.dcPrevIn = g, e[t] = this.dcState * this.gainCur;
		}
	}
};
// src/sim/cartridge.ts
async function nh(e) {
	if (typeof DecompressionStream > "u") throw Error("This browser does not support DecompressionStream('gzip').");
	let t = new DecompressionStream("gzip"), n = t.writable.getWriter(), r = new Uint8Array(e.byteLength);
	r.set(e), n.write(r).then(() => n.close());
	let i = [], a = 0, o = t.readable.getReader();
	for (;;) {
		let { done: e, value: t } = await o.read();
		if (e) break;
		t && (i.push(t), a += t.byteLength);
	}
	let s = new Uint8Array(a), c = 0;
	for (let e of i) s.set(e, c), c += e.byteLength;
	return s;
}
function rh(e, t, n) {
	let r = t, i = t + n;
	for (; r < i && e[r] !== 0;) r++;
	return new TextDecoder("utf-8").decode(e.subarray(t, r)).trim();
}
function ih(e) {
	let t = /* @__PURE__ */ new Map(), n = 0;
	for (; n + 512 <= e.byteLength;) {
		let r = !0;
		for (let t = 0; t < 512; t++) if (e[n + t] !== 0) {
			r = !1;
			break;
		}
		if (r) break;
		let i = rh(e, n, 100), a = rh(e, n + 345, 155), o = (a ? `${a}/${i}` : i).replace(/^\.\//, ""), s = rh(e, n + 124, 12), c = Number.parseInt(s, 8) || 0, l = e[n + 156];
		if ((n += 512) + c > e.byteLength) break;
		(l === 0 || l === 48) && o && t.set(o, e.slice(n, n + c));
		let u = Math.ceil(c / 512) * 512;
		n += u;
	}
	return t;
}
async function ah(e) {
	let t = ih(await nh(e)), n, r = t.get("cover.png");
	if (r) {
		let e = new Uint8Array(r.byteLength);
		e.set(r), n = URL.createObjectURL(new Blob([e], { type: "image/png" }));
	}
	let i = t.get("game.wasm");
	if (!i) {
		for (let [e, n] of t.entries()) if (e.endsWith(".wasm")) {
			i = n;
			break;
		}
	}
	if (i) return {
		kind: "wasm",
		wasmBytes: i,
		coverBlobUrl: n,
		files: t
	};
	let a = t.get("elm.js");
	if (!a) {
		for (let [e, n] of t.entries()) if (e.endsWith(".js")) {
			a = n;
			break;
		}
	}
	if (!a) throw Error("Cartridge archive does not contain an elm-canvas-v1 (.js) or wasm-canvas-v1 (.wasm) entrypoint.");
	return {
		kind: "elm",
		elmCode: new TextDecoder("utf-8").decode(a),
		coverBlobUrl: n,
		files: t
	};
}
async function oh(e) {
	let t = /* @__PURE__ */ Error("No cartridge URL provided");
	for (let n of e) {
		let e = n.trim();
		if (e) try {
			let n = await fetch(e, { cache: "no-cache" });
			if (!n.ok) {
				t = /* @__PURE__ */ Error(`HTTP ${n.status} fetching ${e}`);
				continue;
			}
			return e.toLowerCase().endsWith(".js") ? {
				kind: "elm",
				elmCode: await n.text(),
				files: /* @__PURE__ */ new Map()
			} : e.toLowerCase().endsWith(".wasm") ? {
				kind: "wasm",
				wasmBytes: new Uint8Array(await n.arrayBuffer()),
				files: /* @__PURE__ */ new Map()
			} : await ah(new Uint8Array(await n.arrayBuffer()));
		} catch (e) {
			t = e;
		}
	}
	throw t instanceof Error ? t : Error(String(t));
}
// src/sim/elmHost.ts
function sh() {
	return {
		left: !1,
		right: !1,
		up: !1,
		down: !1,
		a: !1,
		b: !1,
		x: !1,
		y: !1,
		l: !1,
		r: !1,
		start: !1,
		select: !1
	};
}
var ch = class {
	constructor(e, t) {
		A(this, "nowMs", 0), A(this, "nextRafId", 1), A(this, "rafQueue", []), A(this, "lastFrame", {
			draws: [],
			sfx: [],
			muted: !1
		}), A(this, "ports", {}), A(this, "lastPadKey", ""), A(this, "legacyFiveBtn", void 0), A(this, "disposed", !1);
		let n = (t.cartridgeId || "").toLowerCase(), r = (t.title || "").toLowerCase();
		this.legacyFiveBtn = n.includes("diablo") || r.includes("diablo");
		let i = Object.create(null), a = (e, t) => {
			i[e] || (i[e] = []), i[e].push(t);
		}, o = (e, t) => {
			let n = i[e];
			if (n) for (let e = n.length - 1; e >= 0; e--) n[e] === t && n.splice(e, 1);
		}, s = (e) => ({
			nodeType: 1,
			tagName: e || "DIV",
			attributes: [],
			childNodes: [],
			style: {},
			parentNode: null,
			appendChild(e) {
				return e.parentNode = this, this.childNodes.push(e), e;
			},
			removeChild(e) {
				let t = this.childNodes.indexOf(e);
				return t >= 0 && this.childNodes.splice(t, 1), e.parentNode = null, e;
			},
			replaceChild(e, t) {
				let n = this.childNodes.indexOf(t);
				return e.parentNode = this, n >= 0 ? this.childNodes[n] = e : this.childNodes.push(e), t;
			},
			insertBefore(e, t) {
				e.parentNode = this;
				let n = t ? this.childNodes.indexOf(t) : -1;
				return n >= 0 ? this.childNodes.splice(n, 0, e) : this.childNodes.push(e), e;
			},
			setAttribute() {},
			removeAttribute() {},
			addEventListener: a,
			removeEventListener: o
		}), c = {
			hidden: !1,
			visibilityState: "visible",
			body: s("BODY"),
			documentElement: s("HTML"),
			createTextNode(e) {
				return {
					nodeType: 3,
					data: String(e),
					replaceData(e, t, n) {
						this.data = n;
					}
				};
			},
			createElement: s,
			createElementNS(e, t) {
				return s(t);
			},
			createDocumentFragment() {
				return s("#fragment");
			},
			addEventListener: a,
			removeEventListener: o
		}, l = (e) => {
			let t = this.nextRafId++;
			return this.rafQueue.push({
				id: t,
				cb: e
			}), t;
		}, u = (e) => {
			for (let t = this.rafQueue.length - 1; t >= 0; t--) this.rafQueue[t].id === e && this.rafQueue.splice(t, 1);
		}, d = this, f = { now: () => d.nowMs }, p = Date, m = Object.assign(function(...e) {
			return e.length === 0 ? new p(Math.floor(d.nowMs)) : new p(...e);
		}, {
			now: () => Math.floor(d.nowMs),
			parse: p.parse,
			UTC: p.UTC
		}), h = {
			document: c,
			navigator: { userAgent: "rg35xx-pro-web-sim" },
			location: {
				href: "http://rg35xx.local/",
				search: "",
				pathname: "/",
				hash: ""
			},
			performance: f,
			Date: m,
			requestAnimationFrame: l,
			cancelAnimationFrame: u,
			setTimeout: (e) => l(e),
			clearTimeout: u,
			addEventListener: a,
			removeEventListener: o
		};
		h.window = h, h.self = h, Function("window", "self", "document", "requestAnimationFrame", "cancelAnimationFrame", "setTimeout", "clearTimeout", "performance", "Date", "navigator", "location", "addEventListener", "removeEventListener", e).call(h, h, h, c, l, u, h.setTimeout, u, f, m, h.navigator, h.location, a, o);
		let g = h.Elm;
		if (!g?.Main?.init) throw Error("Elm.Main.init was not found in this cartridge bundle.");
		let _ = s("DIV"), v = s("DIV");
		_.appendChild(v);
		let y = {
			debug: !1,
			titleBoss: t.titleBoss ?? 1 + Math.floor(Math.random() * 11),
			seed: t.seed ?? 1 + Math.floor(Math.random() * 0x7ffffffd),
			theme: t.theme ?? "purple"
		}, b = g.Main.init({
			node: v,
			flags: y
		});
		this.ports = b.ports ?? {}, this.ports.sprites?.subscribe((e) => {
			t.callbacks?.onSprites?.(e);
		}), this.ports.audio?.subscribe((e) => {
			t.callbacks?.onAudioBank?.(e);
		}), this.ports.music?.subscribe((e) => {
			t.callbacks?.onMusic?.(String(e));
		}), this.ports.frame?.subscribe((e) => {
			e && Array.isArray(e.draws) && (this.lastFrame = {
				draws: e.draws,
				sfx: Array.isArray(e.sfx) ? e.sfx : [],
				muted: !!e.muted
			});
		}), this.stepRaf(0);
	}
	step(e, t) {
		if (this.disposed) return this.lastFrame;
		let n = this.legacyFiveBtn ? {
			...t,
			up: t.up || t.a,
			down: t.down || t.b || t.x || t.y
		} : t, r = (n.left ? "1" : "0") + (n.right ? "1" : "0") + (n.up ? "1" : "0") + (n.down ? "1" : "0") + (n.a ? "1" : "0") + (n.b ? "1" : "0") + (n.x ? "1" : "0") + (n.y ? "1" : "0") + (n.l ? "1" : "0") + (n.r ? "1" : "0") + (n.start ? "1" : "0") + (n.select ? "1" : "0");
		return r !== this.lastPadKey && this.ports.gamepads && (this.lastPadKey = r, this.ports.gamepads.send([
			n,
			sh(),
			sh(),
			sh()
		])), this.lastFrame = {
			draws: this.lastFrame.draws,
			sfx: [],
			muted: this.lastFrame.muted
		}, this.stepRaf(e), this.lastFrame;
	}
	stepRaf(e) {
		this.nowMs += e;
		let t = this.rafQueue;
		this.rafQueue = [];
		for (let e = 0; e < t.length; e++) t[e].cb(this.nowMs);
	}
	dispose() {
		this.disposed = !0, this.rafQueue = [];
	}
};
// src/sim/wasmHost.ts
function lh(e) {
	switch ((e || "").toLowerCase().trim()) {
		case "ruby": return 1;
		case "teal": return 2;
		case "stealth": return 3;
		case "forest": return 4;
		default: return 0;
	}
}
function uh(e) {
	let t = e >>> 0;
	return `#${(t >>> 24 & 255).toString(16).padStart(2, "0")}${(t >>> 16 & 255).toString(16).padStart(2, "0")}${(t >>> 8 & 255).toString(16).padStart(2, "0")}`;
}
function dh(e) {
	let t = 0;
	return e.left && (t |= 1), e.right && (t |= 2), e.up && (t |= 4), e.down && (t |= 8), e.start && (t |= 16), e.a && (t |= 32), e.b && (t |= 64), e.x && (t |= 128), e.y && (t |= 256), e.l && (t |= 512), e.r && (t |= 1024), e.select && (t |= 2048), t;
}
var fh = 65536, ph = 1e3, mh = class e {
	constructor() {
		A(this, "memory", null), A(this, "fnStep", null), A(this, "stepArity", 4), A(this, "draws", []), A(this, "sfx", []), A(this, "disposed", !1), A(this, "saveStorageKey", null), A(this, "savedBytes", /* @__PURE__ */ new Uint8Array()), A(this, "savedStr", ""), A(this, "saveDirty", !1), A(this, "lastFlushMs", 0);
	}
	static async create(t, n) {
		let r = new e(), i = new TextDecoder("utf-8"), a = new TextEncoder();
		if (n.cartridgeId) {
			r.saveStorageKey = `gaymboiii:save:${n.cartridgeId}`;
			try {
				let e = globalThis.localStorage?.getItem(r.saveStorageKey);
				if (e) {
					let t = a.encode(e);
					t.byteLength > fh && (t = t.slice(0, fh)), r.savedBytes = t, r.savedStr = i.decode(t);
				}
			} catch {}
		}
		let o = (e, t) => {
			if (!r.memory || t <= 0) return "";
			let n = new Uint8Array(r.memory.buffer, e >>> 0, t >>> 0);
			return i.decode(n);
		}, s = { gb: {
			draw_rect(e, t, n, i, a) {
				r.draws.push([
					"r",
					e,
					t,
					n,
					i,
					uh(a)
				]);
			},
			draw_circle(e, t, n, i, a) {
				r.draws.push([
					"c",
					e,
					t,
					n,
					uh(i),
					a !== 0
				]);
			},
			draw_line(e, t, n, i, a, o) {
				r.draws.push([
					"l",
					e,
					t,
					n,
					i,
					a,
					uh(o)
				]);
			},
			draw_text(e, t, n, i, a, s, c) {
				r.draws.push([
					"t",
					o(e, t),
					n,
					i,
					uh(a),
					s,
					c
				]);
			},
			draw_sprite(e, t, n, i, a, s, c, l) {
				r.draws.push([
					"s",
					o(e, t),
					n,
					i,
					a,
					s !== 0,
					c !== 0,
					l
				]);
			},
			set_alpha(e) {
				r.draws.push(["a", e]);
			},
			play_sfx(e, t) {
				r.sfx.push(o(e, t));
			},
			set_music(e, t) {
				let r = o(e, t);
				r && n.callbacks?.onMusic?.(r);
			},
			register_sprites_json(e, t) {
				let r = o(e, t);
				if (!r) return;
				let i = JSON.parse(r);
				n.callbacks?.onSprites?.(i);
			},
			register_audio_json(e, t) {
				let r = o(e, t);
				if (!r) return;
				let i = JSON.parse(r);
				n.callbacks?.onAudioBank?.(i);
			},
			epoch_ms() {
				return BigInt(Math.trunc(n.epochMs ?? Date.now()));
			},
			load_state(e, t) {
				let n = r.savedBytes.byteLength;
				if (n === 0) return 0;
				if (e === 0 && t === 0) return n;
				if (!r.memory || t <= 0) return 0;
				let i = Math.min(n, t >>> 0);
				return new Uint8Array(r.memory.buffer, e >>> 0, i).set(r.savedBytes.subarray(0, i)), i;
			},
			save_state(e, t) {
				let n = t >>> 0;
				if (n === 0 || n > fh) return;
				let i = o(e, n);
				if (!i || i === r.savedStr) return;
				r.savedStr = i, r.savedBytes = a.encode(i), r.saveDirty = !0;
				let s = Date.now();
				(r.lastFlushMs === 0 || s - r.lastFlushMs >= ph) && r.flushSave();
			},
			panic(e, t) {
				throw Error(`WASM cartridge panic: ${o(e, t)}`);
			},
			dbg(e, t) {}
		} }, c = new Uint8Array(t.byteLength);
		c.set(t);
		let { instance: l } = await WebAssembly.instantiate(c, s), u = l.exports;
		if (!(u.memory instanceof WebAssembly.Memory)) throw Error("WASM cartridge does not export linear memory.");
		let d = u.gb_init, f = u.gb_step;
		if (typeof d != "function" || typeof f != "function") throw Error("WASM cartridge is missing required gb_init / gb_step exports.");
		r.memory = u.memory, r.fnStep = f, r.stepArity = f.length;
		let p = (n.seed ?? 1 + Math.floor(Math.random() * 0x7ffffffd)) >>> 0, m = lh(n.theme);
		return d.length >= 2 ? d(p, m) : d(p), r;
	}
	step(e, t) {
		if (this.disposed || !this.fnStep) return {
			draws: this.draws,
			sfx: [],
			muted: !1
		};
		this.draws = [], this.sfx = [];
		let n = dh(t);
		return this.stepArity >= 6 ? this.fnStep(e, n, 0, 0, 0, 0) : this.fnStep(e, n, 0, 0), {
			draws: this.draws,
			sfx: this.sfx,
			muted: !1
		};
	}
	flushSave() {
		if (this.saveDirty && this.saveStorageKey) try {
			globalThis.localStorage?.setItem(this.saveStorageKey, this.savedStr), this.saveDirty = !1, this.lastFlushMs = Date.now();
		} catch {}
	}
	dispose() {
		this.flushSave(), this.disposed = !0, this.fnStep = null, this.memory = null;
	}
}, hh = {
	" ": [
		0,
		0,
		0,
		0,
		0,
		0,
		0
	],
	"!": [
		4,
		4,
		4,
		4,
		4,
		0,
		4
	],
	"\"": [
		10,
		10,
		10,
		0,
		0,
		0,
		0
	],
	"#": [
		10,
		31,
		10,
		10,
		31,
		10,
		0
	],
	$: [
		4,
		15,
		20,
		14,
		5,
		30,
		4
	],
	"%": [
		24,
		25,
		2,
		4,
		8,
		19,
		3
	],
	"&": [
		8,
		20,
		20,
		8,
		21,
		18,
		13
	],
	"'": [
		4,
		4,
		8,
		0,
		0,
		0,
		0
	],
	"(": [
		2,
		4,
		8,
		8,
		8,
		4,
		2
	],
	")": [
		8,
		4,
		2,
		2,
		2,
		4,
		8
	],
	"*": [
		0,
		4,
		21,
		14,
		21,
		4,
		0
	],
	"+": [
		0,
		4,
		4,
		31,
		4,
		4,
		0
	],
	",": [
		0,
		0,
		0,
		0,
		4,
		4,
		8
	],
	"-": [
		0,
		0,
		0,
		31,
		0,
		0,
		0
	],
	".": [
		0,
		0,
		0,
		0,
		0,
		12,
		12
	],
	"/": [
		1,
		1,
		2,
		4,
		8,
		16,
		16
	],
	0: [
		14,
		17,
		19,
		21,
		25,
		17,
		14
	],
	1: [
		4,
		12,
		4,
		4,
		4,
		4,
		14
	],
	2: [
		14,
		17,
		1,
		2,
		4,
		8,
		31
	],
	3: [
		31,
		2,
		4,
		2,
		1,
		17,
		14
	],
	4: [
		2,
		6,
		10,
		18,
		31,
		2,
		2
	],
	5: [
		31,
		16,
		30,
		1,
		1,
		17,
		14
	],
	6: [
		6,
		8,
		16,
		30,
		17,
		17,
		14
	],
	7: [
		31,
		1,
		2,
		4,
		8,
		8,
		8
	],
	8: [
		14,
		17,
		17,
		14,
		17,
		17,
		14
	],
	9: [
		14,
		17,
		17,
		15,
		1,
		2,
		12
	],
	":": [
		0,
		12,
		12,
		0,
		12,
		12,
		0
	],
	";": [
		0,
		12,
		12,
		0,
		12,
		4,
		8
	],
	"<": [
		2,
		4,
		8,
		16,
		8,
		4,
		2
	],
	"=": [
		0,
		0,
		31,
		0,
		31,
		0,
		0
	],
	">": [
		8,
		4,
		2,
		1,
		2,
		4,
		8
	],
	"?": [
		14,
		17,
		1,
		2,
		4,
		0,
		4
	],
	"@": [
		14,
		17,
		23,
		21,
		23,
		16,
		14
	],
	A: [
		14,
		17,
		17,
		31,
		17,
		17,
		17
	],
	B: [
		30,
		17,
		17,
		30,
		17,
		17,
		30
	],
	C: [
		14,
		17,
		16,
		16,
		16,
		17,
		14
	],
	D: [
		28,
		18,
		17,
		17,
		17,
		18,
		28
	],
	E: [
		31,
		16,
		16,
		30,
		16,
		16,
		31
	],
	F: [
		31,
		16,
		16,
		30,
		16,
		16,
		16
	],
	G: [
		14,
		17,
		16,
		23,
		17,
		17,
		15
	],
	H: [
		17,
		17,
		17,
		31,
		17,
		17,
		17
	],
	I: [
		14,
		4,
		4,
		4,
		4,
		4,
		14
	],
	J: [
		7,
		2,
		2,
		2,
		2,
		18,
		12
	],
	K: [
		17,
		18,
		20,
		24,
		20,
		18,
		17
	],
	L: [
		16,
		16,
		16,
		16,
		16,
		16,
		31
	],
	M: [
		17,
		27,
		21,
		21,
		17,
		17,
		17
	],
	N: [
		17,
		17,
		25,
		21,
		19,
		17,
		17
	],
	O: [
		14,
		17,
		17,
		17,
		17,
		17,
		14
	],
	P: [
		30,
		17,
		17,
		30,
		16,
		16,
		16
	],
	Q: [
		14,
		17,
		17,
		17,
		21,
		18,
		13
	],
	R: [
		30,
		17,
		17,
		30,
		20,
		18,
		17
	],
	S: [
		15,
		16,
		16,
		14,
		1,
		1,
		30
	],
	T: [
		31,
		4,
		4,
		4,
		4,
		4,
		4
	],
	U: [
		17,
		17,
		17,
		17,
		17,
		17,
		14
	],
	V: [
		17,
		17,
		17,
		17,
		17,
		10,
		4
	],
	W: [
		17,
		17,
		17,
		21,
		21,
		27,
		17
	],
	X: [
		17,
		17,
		10,
		4,
		10,
		17,
		17
	],
	Y: [
		17,
		17,
		10,
		4,
		4,
		4,
		4
	],
	Z: [
		31,
		1,
		2,
		4,
		8,
		16,
		31
	],
	"[": [
		14,
		8,
		8,
		8,
		8,
		8,
		14
	],
	"\\": [
		16,
		16,
		8,
		4,
		2,
		1,
		1
	],
	"]": [
		14,
		2,
		2,
		2,
		2,
		2,
		14
	],
	"^": [
		4,
		10,
		17,
		0,
		0,
		0,
		0
	],
	_: [
		0,
		0,
		0,
		0,
		0,
		0,
		31
	],
	"`": [
		8,
		4,
		2,
		0,
		0,
		0,
		0
	],
	a: [
		0,
		0,
		14,
		1,
		15,
		17,
		15
	],
	b: [
		16,
		16,
		30,
		17,
		17,
		17,
		30
	],
	c: [
		0,
		0,
		15,
		16,
		16,
		16,
		15
	],
	d: [
		1,
		1,
		15,
		17,
		17,
		17,
		15
	],
	e: [
		0,
		0,
		14,
		17,
		31,
		16,
		14
	],
	f: [
		6,
		8,
		30,
		8,
		8,
		8,
		8
	],
	g: [
		0,
		0,
		15,
		17,
		15,
		1,
		14
	],
	h: [
		16,
		16,
		30,
		17,
		17,
		17,
		17
	],
	i: [
		4,
		0,
		12,
		4,
		4,
		4,
		14
	],
	j: [
		2,
		0,
		6,
		2,
		2,
		18,
		12
	],
	k: [
		16,
		16,
		18,
		20,
		24,
		20,
		18
	],
	l: [
		12,
		4,
		4,
		4,
		4,
		4,
		14
	],
	m: [
		0,
		0,
		26,
		21,
		21,
		21,
		21
	],
	n: [
		0,
		0,
		30,
		17,
		17,
		17,
		17
	],
	o: [
		0,
		0,
		14,
		17,
		17,
		17,
		14
	],
	p: [
		0,
		0,
		30,
		17,
		30,
		16,
		16
	],
	q: [
		0,
		0,
		15,
		17,
		15,
		1,
		1
	],
	r: [
		0,
		0,
		22,
		25,
		16,
		16,
		16
	],
	s: [
		0,
		0,
		15,
		16,
		14,
		1,
		30
	],
	t: [
		8,
		8,
		30,
		8,
		8,
		9,
		6
	],
	u: [
		0,
		0,
		17,
		17,
		17,
		17,
		15
	],
	v: [
		0,
		0,
		17,
		17,
		17,
		10,
		4
	],
	w: [
		0,
		0,
		17,
		17,
		21,
		21,
		10
	],
	x: [
		0,
		0,
		17,
		10,
		4,
		10,
		17
	],
	y: [
		0,
		0,
		17,
		17,
		15,
		1,
		14
	],
	z: [
		0,
		0,
		31,
		2,
		4,
		8,
		31
	],
	"{": [
		2,
		4,
		4,
		8,
		4,
		4,
		2
	],
	"|": [
		4,
		4,
		4,
		4,
		4,
		4,
		4
	],
	"}": [
		8,
		4,
		4,
		2,
		4,
		4,
		8
	],
	"~": [
		0,
		0,
		8,
		21,
		2,
		0,
		0
	]
};
function $(e, t) {
	let n = t.get(e);
	if (n) return n;
	let r = (e || "").trim(), i = {
		r: 255,
		g: 255,
		b: 255,
		a: 255
	};
	if (r.startsWith("#")) {
		let e = r.slice(1);
		e.length === 3 ? i = {
			r: Number.parseInt(e[0] + e[0], 16) || 0,
			g: Number.parseInt(e[1] + e[1], 16) || 0,
			b: Number.parseInt(e[2] + e[2], 16) || 0,
			a: 255
		} : e.length === 6 ? i = {
			r: Number.parseInt(e.slice(0, 2), 16) || 0,
			g: Number.parseInt(e.slice(2, 4), 16) || 0,
			b: Number.parseInt(e.slice(4, 6), 16) || 0,
			a: 255
		} : e.length === 8 && (i = {
			r: Number.parseInt(e.slice(0, 2), 16) || 0,
			g: Number.parseInt(e.slice(2, 4), 16) || 0,
			b: Number.parseInt(e.slice(4, 6), 16) || 0,
			a: Number.parseInt(e.slice(6, 8), 16) || 0
		});
	} else if (r.startsWith("rgba(") || r.startsWith("rgb(")) {
		let e = r.match(/rgba?\(\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)(?:\s*,\s*([\d.]+))?\s*\)/i);
		e && (i = {
			r: Math.max(0, Math.min(255, Math.round(Number(e[1])))),
			g: Math.max(0, Math.min(255, Math.round(Number(e[2])))),
			b: Math.max(0, Math.min(255, Math.round(Number(e[3])))),
			a: e[4] === void 0 ? 255 : Math.max(0, Math.min(255, Math.round(Number(e[4]) * 255)))
		});
	} else r === "transparent" && (i = {
		r: 0,
		g: 0,
		b: 0,
		a: 0
	});
	return t.set(e, i), i;
}
var gh = class {
	constructor(e) {
		A(this, "ctx", void 0), A(this, "width", 384), A(this, "height", 240), A(this, "imageData", void 0), A(this, "pix", void 0), A(this, "alpha", 255), A(this, "sprites", /* @__PURE__ */ new Map()), A(this, "colorCache", /* @__PURE__ */ new Map()), this.ctx = e, this.imageData = e.createImageData(384, 240), this.pix = this.imageData.data;
	}
	clearSprites() {
		this.sprites.clear();
	}
	bakeSprites(e) {
		if (this.sprites.clear(), !e || !Array.isArray(e.sprites)) return;
		let t = e.palette ?? {};
		for (let n of e.sprites) {
			let e = n.id ?? "", r = n.rows ?? [], i = r.length, a = i > 0 ? r[0].length : 0;
			if (!e || a <= 0 || i <= 0) continue;
			let o = n.pal ?? {}, s = new Uint8ClampedArray(a * i * 4), c = new Uint8ClampedArray(a * i * 4);
			for (let e = 0; e < i; e++) {
				let n = r[e];
				for (let r = 0; r < n.length && r < a; r++) {
					let i = n[r];
					if (i === ".") continue;
					let l = o[i] ?? t[i];
					if (!l) continue;
					let u = $(l, this.colorCache);
					if (u.a === 0) continue;
					let d = (e * a + r) * 4;
					s[d] = u.r, s[d + 1] = u.g, s[d + 2] = u.b, s[d + 3] = u.a, c[d] = 252, c[d + 1] = 252, c[d + 2] = 252, c[d + 3] = 255;
				}
			}
			this.sprites.set(e, {
				w: a,
				h: i,
				img: s,
				flash: c
			});
		}
	}
	render(e) {
		this.alpha = 255, this.clear(0, 0, 0);
		for (let t = 0; t < e.length; t++) {
			let n = e[t];
			if (!(!Array.isArray(n) || n.length < 2)) switch (n[0]) {
				case "r": {
					let e = Math.round(Number(n[1]) || 0), t = Math.round(Number(n[2]) || 0), r = Math.round(Number(n[3]) || 0), i = Math.round(Number(n[4]) || 0);
					if (r <= 0 || i <= 0) continue;
					let a = $(String(n[5] ?? "#fff"), this.colorCache);
					this.fillRect(e, t, r, i, a);
					break;
				}
				case "s": {
					let e = this.sprites.get(String(n[1] ?? ""));
					if (!e) continue;
					let t = Number(n[2]) || 0, r = Number(n[3]) || 0, i = Number(n[4]) || 0, a = !!n[5], o = !!n[6], s = Number(n[7]) > 0 ? Number(n[7]) : 1, c = e.w * s, l = e.h * s, u, d;
					i === 0 ? (u = Math.round(t), d = Math.round(r)) : i === 1 ? (u = Math.round(t - c / 2), d = Math.round(r - l)) : (u = Math.round(t - c / 2), d = Math.round(r - l / 2)), this.blitSprite(e.w, e.h, o ? e.flash : e.img, u, d, s, a);
					break;
				}
				case "t": {
					let e = String(n[1] ?? "").toUpperCase();
					if (!e) continue;
					let t = Number(n[2]) || 0, r = Math.round(Number(n[3]) || 0), i = $(String(n[4] ?? "#fff"), this.colorCache), a = Number(n[5]) || 0, o = Math.max(1, Math.round(Number(n[6]) || 1)), s = (e.length * 6 - 1) * o, c = Math.round(t);
					a === 1 ? c = Math.round(t - s / 2) : a === 2 && (c = Math.round(t) - s), this.drawText(c, r, e, i, o);
					break;
				}
				case "c": {
					let e = Math.round(Number(n[1]) || 0), t = Math.round(Number(n[2]) || 0), r = Number(n[3]) || 0, i = $(String(n[4] ?? "#fff"), this.colorCache), a = n[5] === void 0 || !!n[5];
					this.drawPixelCircle(e, t, r, i, a);
					break;
				}
				case "l": {
					let e = Number(n[1]) || 0, t = Number(n[2]) || 0, r = Number(n[3]) || 0, i = Number(n[4]) || 0, a = Math.max(1, Math.round(Number(n[5]) || 1)), o = $(String(n[6] ?? "#fff"), this.colorCache);
					this.drawPixelLine(e, t, r, i, a, o);
					break;
				}
				case "a": {
					let e = Math.max(0, Math.min(1, Number(n[1]) || 0));
					this.alpha = Math.round(e * 255);
				}
			}
		}
		this.alpha = 255, this.ctx.putImageData(this.imageData, 0, 0);
	}
	renderLoadingSplash(e, t, n, r) {
		let i = im(n), a = $(i.bg, this.colorCache), o = $(i.glow, this.colorCache), s = $(i.header, this.colorCache), c = $(i.headerRule, this.colorCache), l = $(i.pillBg, this.colorCache), u = $(i.pillBorder, this.colorCache), d = $(i.pillText, this.colorCache), f = $(i.cardSel, this.colorCache), p = $(i.ctaBorder, this.colorCache), m = $(i.cardBorder, this.colorCache), h = $(i.text, this.colorCache);
		this.alpha = 255;
		for (let e = 0; e < 240; e++) {
			let t = (e - 112) / 132, n = t * t, r = e * 384 * 4;
			for (let e = 0; e < 384; e++) {
				let t = (e - 192) / 210, i = 1 - Math.sqrt(t * t + n) * .88;
				i < 0 && (i = 0), i *= i;
				let s = r + e * 4;
				this.pix[s] = Math.round(a.r + (o.r - a.r) * i), this.pix[s + 1] = Math.round(a.g + (o.g - a.g) * i), this.pix[s + 2] = Math.round(a.b + (o.b - a.b) * i), this.pix[s + 3] = 255;
			}
		}
		this.fillRect(0, 0, 384, 25, s), this.fillRect(0, 25, 384, 1, c), this.drawText(12, 9, "GAYMBOIII OS", h, 1), this.fillRect(313, 7, 61, 11, l), this.drawRectOutline(313, 7, 61, 11, u), this.drawText(317, 9, "CARTRIDGE", d, 1), this.fillRect(95, 38, 202, 154, {
			r: 3,
			g: 2,
			b: 6,
			a: 185
		}), this.fillRect(91, 33, 202, 154, f), this.drawRectOutline(91, 33, 202, 154, p), this.fillRect(94, 36, 196, 148, a), this.drawRectOutline(94, 36, 196, 148, m);
		let g = e.toUpperCase(), _ = 2, v = (g.length * 6 - 1) * _;
		v > 360 && (_ = 1, v = (g.length * 6 - 1) * _);
		let y = Math.floor((384 - v) / 2);
		this.drawText(y + 1, 196, g, {
			r: 8,
			g: 4,
			b: 16,
			a: 255
		}, _), this.drawText(y, 194, g, h, _);
		let b = t.toUpperCase(), ee = b.length * 6 - 1, x = ee + 14, S = Math.floor((384 - x) / 2);
		this.fillRect(S, 214, x, 13, l), this.drawRectOutline(S, 214, x, 13, u), this.drawText(Math.floor((384 - ee) / 2), 217, b, d, 1), this.ctx.putImageData(this.imageData, 0, 0), r && r.complete && r.naturalWidth > 0 && (this.ctx.imageSmoothingEnabled = !1, this.ctx.drawImage(r, 96, 38, 192, 144));
	}
	clear(e, t, n) {
		let r = this.pix;
		for (let i = 0; i < r.length; i += 4) r[i] = e, r[i + 1] = t, r[i + 2] = n, r[i + 3] = 255;
	}
	setPixel(e, t, n) {
		if (e < 0 || t < 0 || e >= 384 || t >= 240) return;
		let r = n.a * this.alpha / 255;
		if (r <= 0) return;
		let i = (t * 384 + e) * 4;
		if (r >= 254.5) this.pix[i] = n.r, this.pix[i + 1] = n.g, this.pix[i + 2] = n.b, this.pix[i + 3] = 255;
		else {
			let e = r / 255, t = 1 - e;
			this.pix[i] = Math.round(n.r * e + this.pix[i] * t), this.pix[i + 1] = Math.round(n.g * e + this.pix[i + 1] * t), this.pix[i + 2] = Math.round(n.b * e + this.pix[i + 2] * t), this.pix[i + 3] = 255;
		}
	}
	fillRect(e, t, n, r, i) {
		let a = Math.max(0, e), o = Math.max(0, t), s = Math.min(384, e + n), c = Math.min(240, t + r);
		if (a >= s || o >= c) return;
		let l = i.a * this.alpha / 255;
		if (l <= 0) return;
		let u = this.pix;
		if (l >= 254.5) {
			for (let e = o; e < c; e++) {
				let t = (e * 384 + a) * 4;
				for (let e = a; e < s; e++) u[t] = i.r, u[t + 1] = i.g, u[t + 2] = i.b, u[t + 3] = 255, t += 4;
			}
			return;
		}
		let d = l / 255, f = 1 - d;
		for (let e = o; e < c; e++) {
			let t = (e * 384 + a) * 4;
			for (let e = a; e < s; e++) u[t] = Math.round(i.r * d + u[t] * f), u[t + 1] = Math.round(i.g * d + u[t + 1] * f), u[t + 2] = Math.round(i.b * d + u[t + 2] * f), u[t + 3] = 255, t += 4;
		}
	}
	drawRectOutline(e, t, n, r, i) {
		this.fillRect(e, t, n, 1, i), this.fillRect(e, t + r - 1, n, 1, i), this.fillRect(e, t, 1, r, i), this.fillRect(e + n - 1, t, 1, r, i);
	}
	drawText(e, t, n, r, i) {
		let a = e;
		for (let e = 0; e < n.length; e++) {
			let o = hh[n[e]] ?? hh["?"];
			if (o) for (let e = 0; e < 7; e++) {
				let n = o[e];
				if (n !== 0) for (let o = 0; o < 5; o++) n & 1 << 4 - o && (i === 1 ? this.setPixel(a + o, t + e, r) : this.fillRect(a + o * i, t + e * i, i, i, r));
			}
			a += 6 * i;
		}
	}
	blitSprite(e, t, n, r, i, a, o) {
		let s = Math.round(a);
		if (Math.abs(a - s) < 1e-6 && s >= 1) {
			for (let a = 0; a < t; a++) {
				let t = i + a * s;
				if (t + s <= 0 || t >= 240) continue;
				let c = a * e;
				for (let i = 0; i < e; i++) {
					let a = (c + (o ? e - 1 - i : i)) * 4, l = n[a + 3];
					if (l === 0) continue;
					let u = {
						r: n[a],
						g: n[a + 1],
						b: n[a + 2],
						a: l
					}, d = r + i * s;
					s === 1 ? this.setPixel(d, t, u) : this.fillRect(d, t, s, s, u);
				}
			}
			return;
		}
		let c = Math.round(e * a), l = Math.round(t * a);
		if (!(c <= 0 || l <= 0)) for (let a = 0; a < l; a++) {
			let s = i + a;
			if (s < 0 || s >= 240) continue;
			let u = Math.floor(a * t / l) * e;
			for (let t = 0; t < c; t++) {
				let i = r + t;
				if (i < 0 || i >= 384) continue;
				let a = Math.floor(t * e / c), l = (u + (o ? e - 1 - a : a)) * 4, d = n[l + 3];
				d !== 0 && this.setPixel(i, s, {
					r: n[l],
					g: n[l + 1],
					b: n[l + 2],
					a: d
				});
			}
		}
	}
	drawPixelCircle(e, t, n, r, i) {
		let a = Math.max(0, Math.round(n));
		if (i) {
			for (let n = -a; n <= a; n++) {
				let i = Math.floor(Math.sqrt(a * a - n * n));
				this.fillRect(e - i, t + n, i * 2 + 1, 1, r);
			}
			return;
		}
		let o = Math.ceil(a * Math.SQRT2 / 2);
		for (let n = 0; n <= o; n++) {
			let i = Math.round(Math.sqrt(a * a - n * n));
			this.setPixel(e + n, t + i, r), this.setPixel(e + i, t + n, r), this.setPixel(e - n, t + i, r), this.setPixel(e - i, t + n, r), this.setPixel(e + n, t - i, r), this.setPixel(e + i, t - n, r), this.setPixel(e - n, t - i, r), this.setPixel(e - i, t - n, r);
		}
	}
	drawPixelLine(e, t, n, r, i, a) {
		let o = Math.max(1, Math.round(Math.max(Math.abs(n - e), Math.abs(r - t)))), s = Math.floor(i / 2);
		for (let c = 0; c <= o; c++) {
			let l = c / o, u = Math.round(e + (n - e) * l), d = Math.round(t + (r - t) * l);
			i === 1 ? this.setPixel(u, d, a) : this.fillRect(u - s, d - s, i, i, a);
		}
	}
}, _h = /* @__PURE__ */ ad("<div class=gb-sim-stage><div class=gb-sim-device role=application><div class=gb-sim-topbar><div class=\"gb-sim-led-group gb-pixel\"><span></span><span></span></div><div class=\"gb-sim-model gb-pixel\">RG35XX PRO</div><div class=gb-sim-hw-actions><button type=button></button><button type=button class=\"gb-sim-mini-btn gb-pixel\"title=\"Restart Cartridge (R)\"aria-label=\"Restart Cartridge\"></button></div></div><div class=gb-sim-bezel><div class=gb-sim-viewport><canvas class=gb-sim-canvas></canvas><div class=gb-sim-sheen></div><!><!></div><div class=\"gb-sim-bezel-foot gb-pixel\"><span>GAYMBOIII · 384×240</span><span></span></div></div><div class=gb-sim-shoulders><button>L1</button><button>R1</button></div><div class=gb-sim-deck><div class=gb-sim-dpad aria-label=D-Pad><button>▲</button><button>▼</button><button>◀</button><button>▶</button><div class=gb-sim-dpad-center aria-hidden=true></div></div><div class=gb-sim-center-col><button type=button class=\"gb-sim-menu-btn gb-pixel\">M</button><span class=\"gb-sim-caption gb-pixel\"></span></div><div class=gb-sim-abxy aria-label=\"Face Buttons\"><button>X</button><button>Y</button><button>A</button><button>B</button></div></div><div class=gb-sim-bottom-row><div class=gb-sim-pill-col><button></button><span class=\"gb-sim-caption gb-pixel\">SELECT</span></div><div class=gb-sim-speaker aria-hidden=true><span></span><span></span><span></span><span></span><span></span><span></span><span></span><span></span><span></span><span></span><span></span><span></span><span></span><span></span><span></span></div><div class=gb-sim-pill-col><button></button><span class=\"gb-sim-caption gb-pixel\">START</span></div></div></div><div class=gb-sim-legend><span><kbd>WASD</kbd>/<kbd>Arrows</kbd> Move</span><span><kbd>Z</kbd>/<kbd>Space</kbd> A</span><span><kbd>X</kbd> B</span><span><kbd>C</kbd>/<kbd>V</kbd> X/Y</span><span><kbd>Q</kbd>/<kbd>E</kbd> L1/R1</span><span><kbd>Enter</kbd> Start</span><span><kbd>R</kbd> Restart"), eg = /* @__PURE__ */ ad("<button type=button class=gb-sim-audio-pill><span>Tap or press any key for sound"), tg = /* @__PURE__ */ ad("<div class=gb-sim-overlay><div class=gb-pixel style=color:#ffb8c6;font-size:0.84rem>COULD NOT BOOT CARTRIDGE</div><div style=font-size:0.76rem;color:var(--text-sec)></div><button type=button class=\"gb-btn primary sm\">Try Again"), ng = /* @__PURE__ */ ad("<span class=\"gb-sim-gp-badge gb-pixel connected\">GAMEPAD OK"), rg = {
	ArrowLeft: "left",
	KeyA: "left",
	ArrowRight: "right",
	KeyD: "right",
	ArrowUp: "up",
	KeyW: "up",
	ArrowDown: "down",
	KeyS: "down",
	KeyZ: "a",
	KeyK: "a",
	Space: "a",
	KeyX: "b",
	KeyJ: "b",
	KeyC: "x",
	KeyI: "x",
	KeyV: "y",
	KeyU: "y",
	KeyQ: "l",
	KeyE: "r",
	Enter: "start",
	Tab: "select",
	ShiftRight: "select"
}, ig = new Set(Object.keys(rg));
function ag(e) {
	let t, n = null, r = null, i = null, a = 0, o = null, s, c = 0, l = /* @__PURE__ */ new Set(), u = /* @__PURE__ */ new Map(), [d, f] = hl("loading"), [p, m] = hl(""), [h, g] = hl(!1), [_, v] = hl(!0), [y, b] = hl(""), [ee, x] = hl({}), [S, te] = hl(60);
	function ne() {
		let e = sh();
		for (let t of l) e[t] = !0;
		for (let t of u.values()) e[t] = !0;
		if (typeof navigator < "u" && typeof navigator.getGamepads == "function") {
			let t = navigator.getGamepads(), n = "";
			for (let r = 0; r < t.length; r++) {
				let i = t[r];
				if (!i || !i.connected) continue;
				n = i.id;
				let a = (e) => !!i.buttons[e]?.pressed, o = i.axes[0] ?? 0, s = i.axes[1] ?? 0;
				(a(14) || o < -.4) && (e.left = !0), (a(15) || o > .4) && (e.right = !0), (a(12) || s < -.4) && (e.up = !0), (a(13) || s > .4) && (e.down = !0), a(0) && (e.b = !0), a(1) && (e.a = !0), a(2) && (e.y = !0), a(3) && (e.x = !0), a(4) && (e.l = !0), a(5) && (e.r = !0), a(8) && (e.select = !0), a(9) && (e.start = !0);
				break;
			}
			n !== y() && b(n);
		}
		return e;
	}
	function C() {
		let e = {};
		for (let t of l) e[t] = !0;
		for (let t of u.values()) e[t] = !0;
		x(e);
	}
	function w() {
		i && (i.unlock(), v(!i.isUnlocked()));
	}
	function T() {
		a && (window.cancelAnimationFrame(a), a = 0), r?.dispose(), r = null, i?.reset();
	}
	async function re(t, o) {
		if (T(), !n || !i) return;
		n.clearSprites(), i.setAssetFiles(t.files);
		let s = im(e.theme), l = {
			onSprites: (e) => n?.bakeSprites(e),
			onAudioBank: (e) => i?.registerBank(e),
			onMusic: (e) => i?.setTrack(e)
		};
		if (t.kind === "wasm" && t.wasmBytes) {
			let n = await mh.create(t.wasmBytes, {
				cartridgeId: e.cartridgeId,
				theme: s.id,
				callbacks: l
			});
			if (o !== void 0 && o !== c) {
				n.dispose();
				return;
			}
			r = n;
		} else if (t.elmCode) r = new ch(t.elmCode, {
			cartridgeId: e.cartridgeId,
			title: e.title,
			theme: s.id,
			callbacks: l
		});
		else throw Error("Cartridge has neither WASM nor Elm entrypoint.");
		f("running"), m("");
		let u = performance.now(), d = 0, p = u, h = (e) => {
			if (!r || !n || !i) return;
			let t = e - u;
			u = e, (t < 1 || t > 33.3) && (t = 16.666);
			let o = ne(), s = r.step(t, o);
			n.render(s.draws), i.setGameMuted(s.muted);
			for (let e = 0; e < s.sfx.length; e++) i.play(s.sfx[e]);
			if (d++, e - p >= 500) {
				let t = Math.round(d * 1e3 / (e - p));
				t > 0 && te(t), d = 0, p = e;
			}
			a = window.requestAnimationFrame(h);
		};
		a = window.requestAnimationFrame(h);
	}
	async function ie() {
		let t = ++c;
		T(), s && (URL.revokeObjectURL(s), s = void 0), o = null, f("loading"), m("");
		let r = e.theme ?? "COLOR_THEME_PURPLE", i = null;
		e.coverUrl && (i = new Image(), i.crossOrigin = "anonymous", i.src = e.coverUrl, i.onload = () => {
			t === c && d() === "loading" && n?.renderLoadingSplash(e.title, "LOADING...", r, i);
		}), n?.renderLoadingSplash(e.title, "LOADING...", r, i);
		let a = performance.now();
		try {
			let n = await oh(e.urls);
			if (t !== c) {
				n.coverBlobUrl && URL.revokeObjectURL(n.coverBlobUrl);
				return;
			}
			o = n, s = n.coverBlobUrl;
			let r = performance.now() - a;
			if (r < 360 && await new Promise((e) => window.setTimeout(e, 360 - r)), t !== c) return;
			await re(n, t);
		} catch (e) {
			if (t !== c) return;
			f("error"), m(e instanceof Error ? e.message : String(e));
		}
	}
	function E() {
		w(), o ? re(o) : ie();
	}
	function D(e) {
		return {
			onPointerDown: (t) => {
				t.preventDefault(), w(), t.currentTarget.setPointerCapture?.(t.pointerId), u.set(t.pointerId, e), C();
			},
			onPointerUp: (e) => {
				u.delete(e.pointerId), C();
			},
			onPointerCancel: (e) => {
				u.delete(e.pointerId), C();
			},
			onLostPointerCapture: (e) => {
				u.delete(e.pointerId), C();
			}
		};
	}
	eu(() => void 0, () => {
		if (t) {
			let e = t.getContext("2d", { alpha: !1 });
			e && (e.imageSmoothingEnabled = !1, n = new gh(e));
		}
		i = new eh(), v(!i.isUnlocked());
		let r = (t) => {
			if (t.metaKey || t.ctrlKey || t.altKey) return;
			let n = t.target;
			if (n && (n.tagName === "INPUT" || n.tagName === "TEXTAREA")) return;
			if (t.code === "Escape" && e.onExit) {
				t.preventDefault(), e.onExit();
				return;
			}
			if (t.code === "KeyR" && !t.repeat) {
				t.preventDefault(), E();
				return;
			}
			let r = rg[t.code];
			r && (ig.has(t.code) && t.preventDefault(), w(), l.add(r), C());
		}, a = (e) => {
			let t = rg[e.code];
			t && (l.delete(t), C());
		}, o = () => {
			l.clear(), u.clear(), C();
		};
		return window.addEventListener("keydown", r), window.addEventListener("keyup", a), window.addEventListener("blur", o), () => {
			window.removeEventListener("keydown", r), window.removeEventListener("keyup", a), window.removeEventListener("blur", o), c++, T(), i?.close(), i = null, s && (URL.revokeObjectURL(s), s = void 0);
		};
	}), eu(() => `${e.cartridgeId ?? ""}|${e.urls.join(",")}`, () => {
		n && e.urls.length > 0 && ie();
	});
	let O = (e) => !!ee()[e];
	var ae = _h(), k = ae.firstChild, oe = k.firstChild, A = oe.firstChild, se = A.firstChild, ce = se.nextSibling, le = A.nextSibling.nextSibling.firstChild, ue = le.nextSibling, de = oe.nextSibling, fe = de.firstChild, pe = fe.firstChild, me = pe.nextSibling.nextSibling, he = me.nextSibling, ge = fe.nextSibling.firstChild.nextSibling, _e = de.nextSibling, et = _e.firstChild, tt = et.nextSibling, nt = _e.nextSibling, rt = nt.firstChild, it = rt.firstChild, at = it.nextSibling, ot = at.nextSibling, st = ot.nextSibling, ct = rt.nextSibling, lt = ct.firstChild, j = lt.nextSibling, ut = ct.nextSibling.firstChild, M = ut.nextSibling, N = M.nextSibling, P = N.nextSibling, dt = nt.nextSibling.firstChild, F = dt.firstChild, ft = dt.nextSibling.nextSibling.firstChild, I = k.nextSibling;
	Y(ce, (() => {
		var e = fu(() => d() === "running");
		return () => e() ? "LIVE" : d() === "loading" ? "BOOT" : "ERR";
	})()), le._$$click = function() {
		if (!i) return;
		w();
		let e = !h();
		g(e), i.setUserMuted(e);
	}, Y(le, (() => {
		var e = fu(() => !!h());
		return () => e() ? tu(um, { size: 14 }) : tu(dm, { size: 14 });
	})()), ue._$$click = E, Y(ue, tu(lm, { size: 14 })), fe._$$click = w, tf(pe, "width", 384), tf(pe, "height", 240);
	var L = t;
	return typeof L == "function" || Array.isArray(L) ? hf(() => L, pe) : t = pe, Y(fe, (() => {
		var e = fu(() => !(d() !== "running" || !_() || h()));
		return () => e() ? (() => {
			var e = eg(), t = e.firstChild;
			return e._$$click = (e) => {
				e.stopPropagation(), w();
			}, Y(e, tu(dm, { size: 14 }), t), e;
		})() : void 0;
	})(), me), Y(fe, (() => {
		var e = fu(() => d() === "error");
		return () => e() ? (() => {
			var e = tg(), t = e.firstChild.nextSibling, n = t.nextSibling;
			return Y(t, p), n._$$click = () => void ie(), e;
		})() : void 0;
	})(), he), Y(ge, (() => {
		var e = fu(() => d() === "running");
		return () => e() ? `${S()} FPS` : "LOADING";
	})()), q(et, [{
		type: "button",
		get class() {
			return `gb-sim-shoulder-btn gb-pixel${O("l") ? " pressed" : ""}`;
		}
	}, () => D("l")], !0), q(tt, [{
		type: "button",
		get class() {
			return `gb-sim-shoulder-btn gb-pixel${O("r") ? " pressed" : ""}`;
		}
	}, () => D("r")], !0), q(it, [{
		type: "button",
		get class() {
			return `gb-sim-dpad-arm gb-sim-dpad-up${O("up") ? " pressed" : ""}`;
		},
		"aria-label": "Up"
	}, () => D("up")], !0), q(at, [{
		type: "button",
		get class() {
			return `gb-sim-dpad-arm gb-sim-dpad-down${O("down") ? " pressed" : ""}`;
		},
		"aria-label": "Down"
	}, () => D("down")], !0), q(ot, [{
		type: "button",
		get class() {
			return `gb-sim-dpad-arm gb-sim-dpad-left${O("left") ? " pressed" : ""}`;
		},
		"aria-label": "Left"
	}, () => D("left")], !0), q(st, [{
		type: "button",
		get class() {
			return `gb-sim-dpad-arm gb-sim-dpad-right${O("right") ? " pressed" : ""}`;
		},
		"aria-label": "Right"
	}, () => D("right")], !0), af(lt, "click", e.onExit ?? E, !0), Y(j, () => e.onExit ? "MENU" : "RST"), q(ut, [{
		type: "button",
		get class() {
			return `gb-sim-face-btn gb-sim-btn-x gb-pixel${O("x") ? " pressed" : ""}`;
		}
	}, () => D("x")], !0), q(M, [{
		type: "button",
		get class() {
			return `gb-sim-face-btn gb-sim-btn-y gb-pixel${O("y") ? " pressed" : ""}`;
		}
	}, () => D("y")], !0), q(N, [{
		type: "button",
		get class() {
			return `gb-sim-face-btn gb-sim-btn-a gb-pixel${O("a") ? " pressed" : ""}`;
		}
	}, () => D("a")], !0), q(P, [{
		type: "button",
		get class() {
			return `gb-sim-face-btn gb-sim-btn-b gb-pixel${O("b") ? " pressed" : ""}`;
		}
	}, () => D("b")], !0), q(F, [{
		type: "button",
		get class() {
			return `gb-sim-pill-btn${O("select") ? " pressed" : ""}`;
		},
		"aria-label": "Select"
	}, () => D("select")], !1), q(ft, [{
		type: "button",
		get class() {
			return `gb-sim-pill-btn${O("start") ? " pressed" : ""}`;
		},
		"aria-label": "Start"
	}, () => D("start")], !1), Y(I, (() => {
		var e = fu(() => !!y());
		return () => e() ? ng() : void 0;
	})(), null), du(() => ({
		e: `RG35XX Pro Simulator — ${e.title}`,
		t: `gb-sim-led ${d()}`,
		a: `gb-sim-mini-btn gb-pixel${h() ? "" : " active"}`,
		o: h() ? "Unmute Audio" : "Mute Audio",
		i: h() ? "Unmute Audio" : "Mute Audio",
		n: e.onExit ? "Back to Game Library (Esc)" : "Restart Cartridge (R)"
	}), ({ e, t, a: n, o: r, i, n: a }, o) => {
		e !== o?.e && tf(k, "aria-label", e), rf(se, t, o?.t), rf(le, n, o?.a), r !== o?.o && tf(le, "title", r), i !== o?.i && tf(le, "aria-label", i), a !== o?.n && tf(lt, "title", a);
	}), ae;
}
od(["click"]);
// src/sim/standalone.tsx
var og = !1;
function sg() {
	if (og || typeof document > "u") return;
	og = !0;
	let e = document.createElement("style");
	e.setAttribute("data-rg35xx-pro-sim", "1"), e.textContent = `${em}
${tm}`, document.head.appendChild(e);
}
function cg(e, t) {
	return sg(), t.theme && am(t.theme), rd(() => tu(ag, t), e);
}
var lg = class extends HTMLElement {
	constructor(...e) {
		super(...e), A(this, "dispose", null);
	}
	static get observedAttributes() {
		return [
			"src",
			"title",
			"cover",
			"theme",
			"cartridge-id"
		];
	}
	connectedCallback() {
		this.mount();
	}
	attributeChangedCallback() {
		this.isConnected && this.mount();
	}
	disconnectedCallback() {
		this.dispose?.(), this.dispose = null;
	}
	mount() {
		this.dispose?.(), this.dispose = null, this.innerHTML = "";
		let e = (this.getAttribute("src") || "").trim();
		if (!e) return;
		let t = e.split(",").map((e) => e.trim()).filter(Boolean);
		this.dispose = cg(this, {
			cartridgeId: this.getAttribute("cartridge-id") || void 0,
			title: this.getAttribute("title") || "GAYMBOIII Cartridge",
			coverUrl: this.getAttribute("cover") || void 0,
			theme: this.getAttribute("theme") || "purple",
			urls: t
		});
	}
};
typeof customElements < "u" && !customElements.get("rg35xx-pro-sim") && customElements.define("rg35xx-pro-sim", lg);
export { ch as BrowserElmHost, gh as PixelRenderer, ag as RG35XXProSim, eh as WebChiptuneSynth, oh as loadCartridgeFromUrls, cg as mountRG35XXProSim, ah as unpackCartridgeArchive };
