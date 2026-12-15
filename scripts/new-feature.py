#!/usr/bin/env python3
"""Generate a feature folder that already follows the project's conventions.

    ./scripts/new-feature.py Journal
    ./scripts/new-feature.py Journal --layers domain,data
    ./scripts/new-feature.py Journal --dry-run

Writes `<App>/Features/<Name>/` with only the layers asked for, and its tests under
`<App>Tests/Features/<Name>/`:

    presentation  <Name>View, <Name>ViewModel, <Name>ViewState   (+ <Name>ViewModelTests)
    domain        <Name> (the model), <Name>Repository (the protocol)
    data          API<Name>Repository                          (+ <Name>RepositoryTests)

Presentation without domain is a view that renders its inputs: no view model, no test.
Data implements the domain protocol, so it needs domain alongside it.

The templates live in scripts/templates/feature/. The output passes SwiftFormat and SwiftLint
unchanged; if you edit a template, generate a feature and run `make quick` to keep it so.
Nothing is overwritten: if any file it would write exists, it writes none.
"""

import argparse
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TEMPLATES = Path(__file__).resolve().parent / "templates" / "feature"

LAYERS = ("presentation", "domain", "data")
LAYER_ALIASES = {"p": "presentation", "d": "domain", "presentation": "presentation",
                 "domain": "domain", "data": "data"}

# UpperCamelCase: a capital, then letters and digits, with at least one lowercase letter so
# an all-caps acronym (which would lowercase to something unreadable) is refused.
UPPER_CAMEL = re.compile(r"^[A-Z][A-Za-z0-9]*$")
# The generated lines are pre-wrapped to stay under SwiftFormat's 120-column limit, which holds
# up to this length; past it SwiftFormat would rewrite the output and `make quick` would fail.
MAX_NAME = 20
MIN_NAME = 3

# Names that would shadow a type the generated code, SwiftUI or Foundation already uses,
# where the failure is a confusing compile error far from the cause.
RESERVED = {
    "Animation", "Any", "Array", "Binding", "Bool", "Bundle", "Button", "Calendar", "Character",
    "Color", "Container", "Data", "Date", "Decimal", "Dictionary", "Double", "Environment",
    "Error", "Float", "Font", "Form", "Group", "Image", "Int", "Label", "Link", "List", "Locale",
    "Menu", "Never", "Notification", "Optional", "Picker", "Preview", "Result", "Section", "Self",
    "Set", "State", "String", "Task", "Text", "Theme", "Timer", "Toggle", "Type", "URL", "UUID",
    "View",
    # Modules the generated files import: a type with a module's name breaks qualified lookups.
    "Combine", "FactoryKit", "Foundation", "Observation", "PostHog", "Sentry", "StoreKit",
    "SuperwallKit", "SwiftUI", "Testing", "UIKit", "XCTest",
}

SWIFT_KEYWORDS = {
    "associatedtype", "class", "deinit", "enum", "extension", "fileprivate", "func", "import",
    "init", "inout", "internal", "let", "open", "operator", "private", "precedencegroup",
    "protocol", "public", "rethrows", "static", "struct", "subscript", "typealias", "var",
    "break", "case", "catch", "continue", "default", "defer", "do", "else", "fallthrough", "for",
    "guard", "if", "in", "repeat", "return", "throw", "switch", "where", "while", "as", "false",
    "is", "nil", "self", "super", "throws", "true", "try",
}

COLOR = sys.stdout.isatty() and os.environ.get("NO_COLOR") is None


def paint(text, code):
    return f"\033[{code}m{text}\033[0m" if COLOR else text


def fail(message):
    print(f"{paint('error', '31')}: {message}", file=sys.stderr)
    sys.exit(1)


def words(name):
    """`DailyCheckIn` -> ["Daily", "Check", "In"]; `AIChat` -> ["AI", "Chat"]."""
    return re.findall(r"[A-Z]+(?=[A-Z][a-z]|\d|$)|[A-Z]?[a-z]+|\d+|[A-Z]+", name)


def lower_camel(name):
    """`Journal` -> `journal`, `DailyCheckIn` -> `dailyCheckIn`, `AIChat` -> `aiChat`."""
    parts = words(name)
    return parts[0].lower() + "".join(parts[1:])


def kebab(name):
    return "-".join(part.lower() for part in words(name))


def app_name():
    """The target name, from the one project at the root, so a renamed clone needs no edit."""
    projects = sorted(ROOT.glob("*.xcodeproj"))
    if len(projects) != 1:
        fail(f"expected one .xcodeproj in {ROOT}, found {len(projects)}.")
    app = projects[0].stem
    for folder in (app, f"{app}Tests"):
        if not (ROOT / folder).is_dir():
            fail(f"expected a {folder}/ folder next to {projects[0].name}.")
    return app


def parse_layers(value):
    layers = set()
    for raw in value.split(","):
        key = raw.strip().lower()
        if not key:
            continue
        if key not in LAYER_ALIASES:
            fail(f"unknown layer {raw.strip()!r}. Use any of: {', '.join(LAYERS)}.")
        layers.add(LAYER_ALIASES[key])
    if not layers:
        fail("--layers is empty.")
    if "data" in layers and "domain" not in layers:
        fail("data implements the domain's repository protocol; add domain: --layers domain,data")
    return layers


def validate(name):
    if not UPPER_CAMEL.match(name) or not re.search(r"[a-z]", name):
        fail(f"{name!r} is not UpperCamelCase. Use letters and digits, starting with a capital, e.g. DailyCheckIn.")
    if not MIN_NAME <= len(name) <= MAX_NAME:
        fail(f"{name!r} must be {MIN_NAME} to {MAX_NAME} characters, so every generated type name fits the lint limits.")
    if name in RESERVED:
        fail(f"{name!r} would shadow a type the generated code or SwiftUI already uses. Pick a more specific name.")
    if name.endswith(("View", "ViewModel", "Repository", "State", "Tests")):
        fail(f"{name!r} ends in a suffix the generator adds itself. Name the feature, e.g. Journal, not JournalView.")


def declared_types(app):
    """Every type name declared in the app and test sources."""
    pattern = re.compile(r"\b(?:struct|class|enum|protocol|actor|typealias)\s+([A-Z]\w*)")
    found = set()
    for folder in (app, f"{app}Tests", f"{app}UITests"):
        for path in (ROOT / folder).rglob("*.swift"):
            found.update(pattern.findall(path.read_text(errors="ignore")))
    return found


def plan(name, app, layers):
    """(template, destination) pairs, plus the type names those files declare."""
    feature = Path(app) / "Features" / name
    tests = Path(f"{app}Tests") / "Features" / name
    files, types = [], []
    if "presentation" in layers:
        if "domain" in layers:
            files += [
                ("View.swift.tmpl", feature / "Presentation" / f"{name}View.swift"),
                ("ViewModel.swift.tmpl", feature / "Presentation" / f"{name}ViewModel.swift"),
                ("ViewState.swift.tmpl", feature / "Presentation" / f"{name}ViewState.swift"),
                ("ViewModelTests.swift.tmpl", tests / f"{name}ViewModelTests.swift"),
            ]
            types += [f"{name}View", f"{name}ViewModel", f"{name}ViewState", f"{name}StateView",
                      f"{name}Card", f"Preview{name}Repository", f"{name}ViewModelTests",
                      f"Fake{name}Repository"]
        else:
            files.append(("PlainView.swift.tmpl", feature / "Presentation" / f"{name}View.swift"))
            types += [f"{name}View", f"{name}Placeholder"]
    if "domain" in layers:
        files += [
            ("Model.swift.tmpl", feature / "Domain" / f"{name}.swift"),
            ("Repository.swift.tmpl", feature / "Domain" / f"{name}Repository.swift"),
        ]
        types += [name, f"{name}Repository"]
    if "data" in layers:
        files += [
            ("APIRepository.swift.tmpl", feature / "Data" / f"API{name}Repository.swift"),
            ("RepositoryTests.swift.tmpl", tests / f"{name}RepositoryTests.swift"),
        ]
        types += [f"API{name}Repository", f"{name}RepositoryTests"]
    return files, types


def render(template, values):
    text = (TEMPLATES / template).read_text()
    for key, value in values.items():
        text = text.replace("{{" + key + "}}", value)
    leftover = re.search(r"\{\{\w+\}\}", text)
    if leftover:
        fail(f"{template} has an unknown placeholder {leftover.group(0)}.")
    return text


def swift_identifier(identifier):
    return f"`{identifier}`" if identifier in SWIFT_KEYWORDS else identifier


def follow_ups(name, app, layers):
    lower = lower_camel(name)
    case = swift_identifier(lower)
    steps = []
    if "data" in layers:
        steps.append(
            f"Register the repository in {app}/Core/DI/Container.swift:\n\n"
            f"    // MARK: {name}\n\n"
            f"    var {lower}Repository: Factory<any {name}Repository> {{\n"
            f"        Factory(self) {{ API{name}Repository(http: self.httpClient(), store: self.keyValueStore()) }}\n"
            f"    }}\n\n"
            f"   Then point fetch() in API{name}Repository at your endpoint and shape {name} to match it."
        )
    elif "domain" in layers:
        steps.append(
            f"Implement {name}Repository in Features/{name}/Data/ and register it in Core/DI/Container.swift."
        )
    if "presentation" in layers:
        if "domain" in layers:
            steps.append(
                f"Build the screen where it is shown, from the container:\n\n"
                f"    {name}View(\n"
                f"        viewModel: {name}ViewModel(\n"
                f"            {lower}Repository: Container.shared.{lower}Repository(),\n"
                f"            crashReporter: Container.shared.crashReporter(),\n"
                f"        ),\n"
                f"    )"
            )
        steps.append(
            f"Track the screen: add `case {case} = \"{name}\"` to AnalyticsScreen "
            f"({app}/Core/Analytics/AnalyticsClient.swift),\n"
            f"   then call `analytics.screen(.{case})` when it appears. Give the view model an\n"
            f"   `analytics: any AnalyticsClient = NoOpAnalyticsClient()` initializer parameter and a\n"
            f"   `didAppear()`, as HomeViewModel does, and test it with SpyAnalyticsClient."
        )
        steps.append(
            f"Route to it: add `case {case}` to AppRouter.Route ({app}/App/Navigation/AppRouter.swift)\n"
            f"   and render {name}View for it where the NavigationStack maps routes to views. Add a\n"
            f"   DeepLink case too if a URL or a notification should open it."
        )
        steps.append(
            "Build once in Xcode so the new strings land in Localizable.xcstrings, then translate\n"
            "   them; scripts/check-strings.py fails on a key left untranslated."
        )
    if "presentation" in layers and "domain" in layers:
        steps.append(f"Verify: make unit ONLY={app}Tests/{name}ViewModelTests while iterating, then make quick.")
    else:
        steps.append("Verify: make quick.")
    return steps


def main():
    parser = argparse.ArgumentParser(
        description="Generate a feature folder with its tests, following AGENTS.md.",
        epilog="example: ./scripts/new-feature.py Journal --layers presentation,domain,data",
    )
    parser.add_argument("name", help="the feature name in UpperCamelCase, e.g. Journal or DailyCheckIn")
    parser.add_argument(
        "--layers",
        default=",".join(LAYERS),
        help="comma-separated subset of presentation,domain,data (default: all three)",
    )
    parser.add_argument("-n", "--dry-run", action="store_true", help="print the plan without writing")
    args = parser.parse_args()

    name = args.name.strip()
    validate(name)
    layers = parse_layers(args.layers)
    app = app_name()
    if name == app:
        fail(f"{name!r} is the app's module name; a type with that name breaks `@testable import {app}`.")

    files, types = plan(name, app, layers)

    existing = [dest for _, dest in files if (ROOT / dest).exists()]
    if existing:
        fail("refusing to overwrite:\n" + "\n".join(f"  {path.as_posix()}" for path in existing))

    clashes = sorted(set(types) & declared_types(app))
    if clashes:
        fail(f"these types are already declared in the project: {', '.join(clashes)}. Pick another name.")

    values = {
        "App": app,
        "Name": name,
        "name": lower_camel(name),
        "Title": " ".join(words(name)),
        "path": kebab(name),
    }
    rendered = [(dest, render(template, values)) for template, dest in files]

    print(f"\n{paint('Feature', '1')} {name} {paint('(' + ', '.join(l for l in LAYERS if l in layers) + ')', '2')}\n")
    for dest, _ in rendered:
        print(f"  {paint('create', '32')}  {dest.as_posix()}")

    if args.dry_run:
        print(paint("\nDry run: nothing was written.", "2"))
        return

    for dest, text in rendered:
        path = ROOT / dest
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("x") as handle:
            handle.write(text)

    print(f"\n{paint('Done.', '32')} The folders are synchronized with the project, so no project edit is needed.")
    print("Not automated:\n")
    for index, step in enumerate(follow_ups(name, app, layers), start=1):
        print(f" {index}. {step}\n")


if __name__ == "__main__":
    main()
