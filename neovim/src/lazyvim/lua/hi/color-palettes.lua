local M = {}

-- #272727
-- #EC5F67
-- #ff657a
-- #F29BA7
-- #FF855A
-- #eccc81
-- #a8be81
-- #436493
-- #5d81ab

M.base = {
  -- red = "#ff657a",
  -- maroon = "#F29BA7",
  -- peach = "#ff9b5e",
  -- yellow = "#eccc81",
  -- green = "#a8be81",
  -- teal = "#9cd1bb",
  -- sky = "#A6C9E5",
  -- sapphire = "#86AACC",
  -- blue = "#5d81ab",
  -- lavender = "#ACB6D2",
  -- mauve = "#b18eab",

  red = "#D13C57",
  maroon = "#ff657a",
  peach = "#ff9b5e",
  yellow = "#eccc81",
  green = "#a8be81",
  teal = "#9cd1bb",
  sky = "#67B4E4",
  sapphire = "#86AACC",
  blue = "#5d81ab",
  lavender = "#ACB6D2",
  mauve = "#DA9FAA",
}

---@param value table<string, string>
local extend_base = function(value)
  return vim.tbl_extend("force", M.base, value)
end

M.meowday = extend_base({
  rosewater = "#8C514A",
  flamingo = "#99575B",
  pink = "#925B83",
  mauve = "#7653A6",
  red = "#B54557",
  maroon = "#A34D5B",
  peach = "#A85D28",
  yellow = "#89651E",
  green = "#437A3D",
  teal = "#28796C",
  sky = "#287989",
  sapphire = "#236E94",
  blue = "#3B65A0",
  lavender = "#596BA8",
  text = "#303446",
  subtext1 = "#45475A",
  subtext0 = "#585B70",
  overlay2 = "#6C7086",
  overlay1 = "#7F849C",
  overlay0 = "#9399B2",
  surface2 = "#ACB0BE",
  surface1 = "#BCC0CC",
  surface0 = "#CCD0DA",
  base = "#EFF1F5",
  mantle = "#E6E9EF",
  crust = "#DCE0E8",
})

M.kopicat = extend_base({
  text = "#fcfcfa",
  surface2 = "#535763",
  surface1 = "#3a3d4b",
  surface0 = "#30303b",
  base = "#23232C",
  --base = "#202027",
  mantle = "#1c1d22",
  crust = "#171719",
})

M.naffee = extend_base({
  text = "#D9D6CE",
  overlay0 = "#92939B",
  -- overlay2 = "#535763",
  overlay2 = "#6E7988",
  red = "#D38A8A",
  mauve = "#B8A1D9",
  yellow = "#D8B982",
  green = "#A6C3A5",
  blue = "#A6B5D4",
  sapphire = "#91BFC8",
  sky = "#5d81ab",
})

M.meowthermal = {
  rosewater = "#F2D5CF",
  flamingo = "#EFB8B8",
  pink = "#F0B6D8",
  mauve = "#C6A0F6",
  red = "#ED8796",
  maroon = "#E89AA4",
  peach = "#F5A97F",
  yellow = "#EED49F",
  green = "#A6DA95",
  teal = "#8BD5CA",
  sky = "#91D7E3",
  sapphire = "#7DC4E4",
  blue = "#8AADF4",
  lavender = "#B7BDF8",
  text = "#D5DCEA",
  subtext1 = "#BBC4D9",
  subtext0 = "#A4AEC8",
  overlay2 = "#909BB5",
  overlay1 = "#7B869F",
  overlay0 = "#66718A",
  surface2 = "#585C72",
  surface1 = "#45475A",
  surface0 = "#313244",
  base = "#1E1E2E",
  mantle = "#181825",
  crust = "#11111B",
}

M.meowted = {
  mauve = "#B4A8D6",
  red = "#C97D7E",
  maroon = "#C28B8C",
  peach = "#D49B7E",
  yellow = "#CCB98E",
  green = "#86AD96",
  teal = "#6E9E9B",
  sky = "#7BA7B8",
  sapphire = "#6B95AE",
  blue = "#748FB8",
  lavender = "#9AA4CA",
  rosewater = "#E3C9C4",
  flamingo = "#DFB6B3",
  pink = "#D5B3C8",
  text = "#CDD6E0",
  subtext1 = "#B4BECA",
  subtext0 = "#9AA6B4",
  overlay2 = "#84909F",
  overlay1 = "#6E7988",
  overlay0 = "#596372",
  surface2 = "#4A5463",
  surface1 = "#3A4351",
  surface0 = "#2A323E",
  base = "#1A2029",
  mantle = "#141920",
  crust = "#0F1318",
}

M.wkwk = vim.tbl_extend("force", M.meowted, {
  red = "#ff657a",
  maroon = "#F29BA7",
  peach = "#ff9b5e",
  yellow = "#eccc81",
  green = "#a8be81",
  teal = "#9cd1bb",
  sky = "#A6C9E5",
  sapphire = "#86AACC",
  blue = "#5d81ab",
  lavender = "#ACB6D2",
  mauve = "#b18eab",
})

return M
