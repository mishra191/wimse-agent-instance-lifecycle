# Build the Internet-Draft locally.
#   make        -> versioned .xml, .txt, .html
#   make idnits -> run idnits checks (if installed)
# Bump VERSION for each new revision you submit (00, 01, ...).

DRAFT   := draft-mishra-wimse-agent-instance-lifecycle
VERSION := 00
OUT     := $(DRAFT)-$(VERSION)

RUBY_BIN := /opt/homebrew/opt/ruby/bin
GEM_BIN  := $(wildcard /opt/homebrew/lib/ruby/gems/*/bin)
export PATH := $(RUBY_BIN):$(GEM_BIN):$(PATH)

KDRFC   := kramdown-rfc
XML2RFC ?= .venv/bin/xml2rfc

all: $(OUT).txt $(OUT).html

# kramdown-rfc emits legacy (v2-style) elements; convert to clean v3 XML,
# which is the file to upload to the datatracker.
$(OUT).raw.xml: $(DRAFT).md
	sed -e 's/$(DRAFT)-latest/$(OUT)/' $< | $(KDRFC) > $@

$(OUT).xml: $(OUT).raw.xml
	$(XML2RFC) --v2v3 -o $@ $<
	perl -pi -e 's/\t/  /g; $$_ = "" if m{^\s*<organization/>\s*$$}' $@

$(OUT).txt: $(OUT).xml
	$(XML2RFC) --text -o $@ $<

$(OUT).html: $(OUT).xml
	$(XML2RFC) --html -o $@ $<

idnits: $(OUT).txt
	idnits $<

clean:
	rm -f $(DRAFT)-*.xml $(DRAFT)-*.raw.xml $(DRAFT)-*.txt $(DRAFT)-*.html

.PHONY: all clean idnits
