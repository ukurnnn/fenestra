"""Stage a QML entry point beside the isolated shell it exercises."""
from pathlib import Path


def stage_fixture(shell, name, source_root="../shell"):
    # qmllint resolves the source-tree imports. Quickshell's directory scanner
    # needs the imported files inside the temporary configuration root.
    source = Path(__file__).with_name(name).read_text()
    script = shell / name
    script.write_text(source.replace(f'import "{source_root}', 'import ".'))
    return script
