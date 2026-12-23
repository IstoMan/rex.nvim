.PHONY: test test-live lint syntax

test:
	./scripts/test.sh

test-live:
	./scripts/test-live.sh

lint:
	luacheck lua plugin tests

syntax:
	nvim --headless -u NONE -i NONE -c "lua for _,f in ipairs(vim.fn.glob('lua/rex/*.lua', false, true)) do assert(loadfile(f)) end" -c "qa!"
