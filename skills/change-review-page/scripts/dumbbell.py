#!/usr/bin/env python3
import html
import json
import math
import sys


def nice_step(top):
    raw = top / 4
    power = 10 ** math.floor(math.log10(raw)) if raw > 0 else 1
    for mult in (1, 2, 5, 10):
        if power * mult >= raw:
            return power * mult
    return power * 10


def fmt(v):
    return str(int(v)) if float(v).is_integer() else f"{v:g}"


def build(spec):
    rows = spec["rows"]
    before_name = spec.get("before_label", "before")
    after_name = spec.get("after_label", "after")
    chart_id = spec.get("id", "dumbbell")
    peak = max(max(r["before"], r["after"]) for r in rows) or 1
    step = nice_step(peak)
    top = step * math.ceil(peak / step)
    x0, x1, row_h, y_top = 200.0, 600.0, 40, 20
    height = y_top + row_h * len(rows) + 38
    base_y = y_top + row_h * len(rows) + 2

    def sx(v):
        return round(x0 + (x1 - x0) * v / top, 1)

    out = []
    desc = ". ".join(f'{r["label"]} {fmt(r["before"])} to {fmt(r["after"])}' for r in rows) + "."
    out.append(f'<figure class="card">')
    out.append(f'  <figcaption>{html.escape(spec["caption"])}</figcaption>')
    out.append('  <div class="legend">')
    out.append(f'    <span><span class="sw sw-before"></span>{html.escape(before_name)}</span>')
    out.append(f'    <span><span class="sw sw-after"></span>{html.escape(after_name)}</span>')
    out.append('  </div>')
    out.append(f'  <svg viewBox="0 0 660 {height}" width="100%" role="img" aria-labelledby="{chart_id}Title {chart_id}Desc">')
    out.append(f'    <title id="{chart_id}Title">{html.escape(spec["title"])}</title>')
    out.append(f'    <desc id="{chart_id}Desc">{html.escape(desc)}</desc>')
    tick = 0
    while tick <= top + 1e-9:
        x = sx(tick)
        out.append(f'    <line class="gridline" x1="{x}" y1="{y_top}" x2="{x}" y2="{base_y}"/>')
        out.append(f'    <text x="{x}" y="{base_y + 18}" text-anchor="middle">{fmt(tick)}</text>')
        tick += step
    out.append(f'    <line class="baseline" x1="{x0}" y1="{base_y}" x2="{x1}" y2="{base_y}"/>')
    for i, r in enumerate(rows):
        cy = y_top + row_h * i + 20
        xb, xa = sx(r["before"]), sx(r["after"])
        tip = r.get("title", r["label"])
        out.append(f'    <g class="row" tabindex="0"><title>{html.escape(tip)}: {html.escape(before_name)} {fmt(r["before"])}, {html.escape(after_name)} {fmt(r["after"])}</title>')
        out.append(f'      <rect class="hit" x="0" y="{cy - 20}" width="660" height="{row_h - 2}"/>')
        out.append(f'      <text class="cat" x="176" y="{cy + 4}" text-anchor="end">{html.escape(r["label"])}</text>')
        out.append(f'      <line class="connector" x1="{min(xa, xb)}" y1="{cy}" x2="{max(xa, xb)}" y2="{cy}"/>')
        out.append(f'      <circle class="before" cx="{xb}" cy="{cy}" r="6"/>')
        out.append(f'      <circle class="after" cx="{xa}" cy="{cy}" r="7"/>')
        if abs(xb - xa) < 16:
            out.append(f'      <text class="val" x="{max(xa, xb) + 12}" y="{cy + 4}">{fmt(r["before"])} to {fmt(r["after"])}</text>')
        else:
            low, high = sorted([r["before"], r["after"]])
            out.append(f'      <text class="val" x="{sx(low) - 10}" y="{cy + 4}" text-anchor="end">{fmt(low)}</text>')
            out.append(f'      <text class="val" x="{sx(high) + 12}" y="{cy + 4}">{fmt(high)}</text>')
        out.append('    </g>')
    out.append('  </svg>')
    out.append('  <details>')
    out.append(f'    <summary>{html.escape(spec.get("table_summary", "Table view"))}</summary>')
    out.append('    <table>')
    out.append(f'      <thead><tr><th>Item</th><th class="num">{html.escape(before_name)}</th><th class="num">{html.escape(after_name)}</th><th>Notes</th></tr></thead>')
    out.append('      <tbody>')
    for r in rows:
        out.append(f'        <tr><td>{html.escape(r.get("title", r["label"]))}</td><td class="num">{fmt(r["before"])}</td><td class="num">{fmt(r["after"])}</td><td>{r.get("note_html", "")}</td></tr>')
    out.append('      </tbody>')
    out.append('    </table>')
    out.append('  </details>')
    out.append('</figure>')

    return "\n".join(out)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: dumbbell.py <spec.json>")

    with open(sys.argv[1]) as fh:
        print(build(json.load(fh)))
