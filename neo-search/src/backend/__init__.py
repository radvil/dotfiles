"""neo-search backend package.

Layering (lower layers never import higher ones):

    paths      filesystem locations + palette defaults   (no deps)
    config     config.json + colorschemes                 (paths)
    palette    KDE kdeglobals -> palette                  (paths)
    apps       .desktop application index                 (paths)
    plugins    plugin discovery/normalisation             (paths, config)
    ipc        UNIX-socket client                        (paths)
    daemon     Qt/QML daemon (Backend, icon provider)     (all, + PyQt6)
    cli        argparse entry point                       (all, Qt lazy)

The ``neo-search`` entry file only wires ``src/`` onto ``sys.path`` and
calls :func:`backend.cli.main`.
"""
