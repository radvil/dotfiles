"""Hackerman theme plugin.

Registers the "hackerman" colorscheme through the backend theme API.
This is the pattern for a theme-only plugin: declare THEMES (or use
setup(api)) — no search/activate needed.
"""

THEMES = {
    "hackerman": {
        "name": "hackerman",
        "bg": "#0b0c10",
        "surface": "#14181f",
        "fg": "#d8dee9",
        "muted": "#5c6773",
        "accent": "#50fa7b",
        "border": "#232a34",
    }
}
