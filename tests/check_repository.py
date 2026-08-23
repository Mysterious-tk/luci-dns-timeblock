#!/usr/bin/env python3

import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
errors: list[str] = []


def check(condition: bool, message: str) -> None:
    if not condition:
        errors.append(message)


for path in [
    ROOT / "root/usr/share/luci/menu.d/luci-app-dns-timeblock.json",
    ROOT / "root/usr/share/rpcd/acl.d/luci-app-dns-timeblock.json",
]:
    try:
        json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        errors.append(f"invalid JSON {path.relative_to(ROOT)}: {exc}")

readme = (ROOT / "README.md").read_text(encoding="utf-8")
readme_cn = (ROOT / "README_CN.md").read_text(encoding="utf-8")
check("**English** | [简体中文](README_CN.md)" in readme, "English README language switch is missing")
check("[English](README.md) | **简体中文**" in readme_cn, "Chinese README language switch is missing")

english_headings = re.findall(r"^## (.+)$", readme, re.MULTILINE)
chinese_headings = re.findall(r"^## (.+)$", readme_cn, re.MULTILINE)
check(len(english_headings) == len(chinese_headings), "README section counts differ")
for token in ["23.05", "24.10", "luci-app-dns-timeblock", "luci-i18n-dns-timeblock-zh-cn", "Apache"]:
    check(token in readme and token in readme_cn, f"README parity token is missing: {token}")

js = (ROOT / "htdocs/luci-static/resources/view/dns-timeblock/main.js").read_text(encoding="utf-8")
po = (ROOT / "po/zh_Hans/dns-timeblock.po").read_text(encoding="utf-8")
pot = (ROOT / "po/templates/dns-timeblock.pot").read_text(encoding="utf-8")
msgids = set(re.findall(r"_\('([^']+)'\)", js))
translated = set(re.findall(r'^msgid "(.*)"$', po, re.MULTILINE))
templated = set(re.findall(r'^msgid "(.*)"$', pot, re.MULTILINE))
missing = sorted(msgids - translated)
check(not missing, "missing Simplified Chinese translations: " + ", ".join(missing))
missing_template = sorted(msgids - templated)
check(not missing_template, "missing translation template entries: " + ", ".join(missing_template))
check(
    js.count("o.onclick = L.bind(function(ev, sectionId)") == 3,
    "runtime action buttons must receive the LuCI click event before the section ID",
)
check(
    "rpc.getStatusText(result)" in js,
    "numeric ubus failures must be rendered as meaningful error messages",
)
check(
    "o.optional = true;" in js and "o.cfgvalue = runtimeButtonValue;" in js,
    "domain lists must permit their trailing editor and new rules must hide runtime actions",
)
check(
    "o.renderWidget = renderDomainWidget;" in js
    and "event.key === 'Enter'" in js
    and "event.inputType === 'insertLineBreak'" in js,
    "domain lists must accept mobile keyboard Enter/Confirm events",
)
check(
    "applyRuleOnModalSave(s, this);" in js
    and "viewInstance.handleSaveApply(event, '0')" in js
    and "this.getActiveModalMap()" in js,
    "successfully saving a rule modal must save and apply its UCI changes",
)
check(
    js.count("o.write = function() {};") == 3,
    "runtime action buttons must not persist synthetic UCI options",
)
check(
    "o.default = ALL_WEEKDAYS.slice();" in js
    and "uci.get('dns-timeblock', sectionId, 'weekdays')" in js
    and "return value == null ? null : normalizeWeekdays(value);" in js,
    "weekday selections and missing defaults must round-trip through the canonical UCI cache",
)

makefile = (ROOT / "Makefile").read_text(encoding="utf-8")
for token in [
    "LUCI_NAME:=luci-app-dns-timeblock",
    "LUCI_PKGARCH:=all",
    "PKG_LICENSE:=Apache-2.0",
    "LUCI_MAINTAINER:=toktc tk",
    "https://github.com/toktc/luci-dns-timeblock",
]:
    check(token in makefile, f"Makefile metadata is missing: {token}")

backend = (ROOT / "root/usr/sbin/dns-timeblock").read_text(encoding="utf-8")
check("address=/%s/" in backend, "dnsmasq NXDOMAIN rule generation is missing")
check("--test" in backend, "dnsmasq syntax validation is missing")
check("reload_dnsmasq" in backend and "rollback_targets" in backend, "reload rollback path is missing")

if errors:
    for error in errors:
        print(f"ERROR: {error}", file=sys.stderr)
    raise SystemExit(1)

print("Repository checks passed")
