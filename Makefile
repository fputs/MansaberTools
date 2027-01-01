LUA ?= luajit
PYTHON ?= python3
ADDONS := MansaberTools MansaberTools_Ignore MansaberTools_LFG MansaberTools_Marks MansaberTools_Bags MansaberTools_Fishing MansaberTools_CastBar MansaberTools_SwingTimer MansaberTools_VuhDeux
SOURCES := $(shell find $(ADDONS) tests -name '*.lua' -type f | sort)
SUITES := $(filter-out tests/harness.lua,$(filter tests/%,$(SOURCES)))

.PHONY: check test lint package
check:
	@printf '%s\n' $(SOURCES) | $(LUA) -e 'for path in io.lines() do assert(loadfile(path)) end'
	@$(PYTHON) tools/package.py --check

test:
	@set -e; for suite in $(SUITES); do $(LUA) "$$suite"; done
	@$(PYTHON) tests/test_stage.py $(LUA)

lint:
	luacheck $(ADDONS) tests


package: check
	$(PYTHON) tools/package.py
