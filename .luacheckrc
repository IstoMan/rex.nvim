std = "luajit"
cache = true
codes = true
max_line_length = 120

globals = {
  "vim",
}

read_globals = {
  "vim",
}

files["tests/**/*.lua"] = {
  globals = {
    "vim",
  },
}

files["plugin/*.lua"] = {
  ignore = {
    "122",
  },
}

ignore = {
  "212/_.*",
  "212/self",
}
