{
  lib,
  pkgs,
  ...
}: let
  # ---------------------------------------------------------------------------
  # The reading list.
  #
  # The name is also the TSV filename under ~/.sfeed/feeds, the label in the
  # reader's feed pane, and what you grep — so keep it lowercase and hyphenated.
  #
  # Sixteen feeds, deliberately. The Obsidian RSS Dashboard this replaced
  # carried 69 and produced exactly one read article in two months; scope now
  # matches the vault — Zen practice, personal development, history, science
  # with a biology lean — plus one poem a day.
  # ---------------------------------------------------------------------------
  feeds = [
    # Buddhism
    {
      name = "lions-roar";
      url = "https://www.lionsroar.com/feed/";
    }
    {
      name = "tricycle";
      url = "https://tricycle.org/feed/";
    }
    {
      name = "plum-village";
      url = "https://plumvillage.org/feed";
    }
    {
      name = "hardcore-zen";
      url = "https://hardcorezen.info/feed";
    }

    # Personal development
    {
      name = "marginalian";
      url = "https://www.themarginalian.org/feed/";
    }
    {
      name = "austin-kleon";
      url = "https://austinkleon.com/feed/";
    }
    {
      name = "raptitude";
      url = "https://www.raptitude.com/feed/";
    }
    {
      name = "zen-habits";
      url = "https://zenhabits.net/feed/";
    }

    # History
    {
      name = "jstor-daily";
      url = "https://daily.jstor.org/feed/";
    }
    {
      name = "public-domain-review";
      url = "https://publicdomainreview.org/rss.xml";
    }
    {
      name = "smithsonian-history";
      url = "https://www.smithsonianmag.com/rss/history/";
    }

    # Science, biology-leaning
    {
      name = "quanta-biology";
      url = "https://www.quantamagazine.org/biology/feed/";
    }
    {
      name = "knowable";
      url = "https://knowablemagazine.org/rss";
    }
    {
      name = "nautilus";
      url = "https://nautil.us/feed/";
    }
    {
      name = "aeon";
      url = "https://aeon.co/feed.rss";
    }

    # Poetry — one item a day, the only feed kept outside the four topics
    {
      name = "poem-of-the-day";
      url = "https://www.poetryfoundation.org/rss/poemoftheday";
    }
  ];

  feedLines = lib.concatMapStringsSep "\n" (f: "\tfeed '${f.name}' '${f.url}'") feeds;

  # ---------------------------------------------------------------------------
  # sfeed_note — SFEED_PIPER target: the current item becomes a fleeting note.
  #
  # In the reader, `c` pipes the item's whole TAB-separated line to this, which
  # writes ~/notes/inbox/{uuid}.md with the vault's frontmatter and opens it at
  # "## Why I saved this". This is the capture half of what the Obsidian plugin
  # used to do, minus Obsidian.
  #
  # The article body is deliberately not carried over: sfeed's content field is
  # HTML with escaped newlines, and a fleeting note wants your reaction to the
  # piece, not a copy of it.
  # ---------------------------------------------------------------------------
  sfeedNote = pkgs.writeShellApplication {
    name = "sfeed_note";
    runtimeInputs = with pkgs; [coreutils gnused];
    text = ''
      vault="''${VAULT:-$HOME/notes}"

      # One TSV line on stdin. cut, not `read`, so that errexit can't trip on a
      # line without a trailing newline.
      line=$(head -n 1)
      field() { printf '%s' "$line" | cut -f "$1"; }

      ts=$(field 1)
      title=$(field 2)
      link=$(field 3)

      # YAML-safe double-quoted scalar: titles routinely contain ': '
      yaml() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
      host=$(printf '%s' "$link" | sed -E 's,^[a-z]+://([^/]+).*,\1,; s,^www\.,,')

      # Bare 12-digit uuid from now, bumped a minute at a time on collision.
      t=$(date -u +%s)
      uuid=$(date -u -d "@$t" +%Y%m%d%H%M)
      while [ -e "$vault/inbox/$uuid.md" ]; do
        t=$((t + 60))
        uuid=$(date -u -d "@$t" +%Y%m%d%H%M)
      done

      note="$vault/inbox/$uuid.md"
      {
        echo '---'
        echo "title: \"$(yaml "$title")\""
        echo "date: $(date -u -d "@$t" +%Y-%m-%dT%H:%M:%SZ)"
        echo 'tags: [fleeting]'
        echo "link: $link"
        echo "source: \"$(yaml "$host")\""
        if [ -n "$ts" ]; then
          echo "published: $(date -u -d "@$ts" +%Y-%m-%d)"
        fi
        echo '---'
        echo
        echo '## Why I saved this'
        echo
        echo
        echo '## Related'
        echo
      } > "$note"

      printf 'wrote %s\n' "$note"
      if [ -n "''${EDITOR:-}" ]; then
        exec "$EDITOR" "$note"
      fi
    '';
  };

  # ---------------------------------------------------------------------------
  # sfeed_md — sfeed ships no markdown formatter (plain, html, atom, json,
  # gopher, twtxt, mbox; no md), but the TSV is the interface, so this is it:
  # one markdown file per feed, items under date headings.
  #
  #   sfeed_md ~/.sfeed/feeds/*      → ~/reading/<feed>.md
  #   OUT=/somewhere sfeed_md ...    → elsewhere
  #
  # Output lands outside the vault on purpose — it is regenerated, not written.
  # ---------------------------------------------------------------------------
  sfeedMd = pkgs.writeShellApplication {
    name = "sfeed_md";
    runtimeInputs = with pkgs; [coreutils gawk];
    text = ''
      out="''${OUT:-$HOME/reading}"
      mkdir -p "$out"

      for f in "$@"; do
        name=$(basename "$f")
        awk -v name="$name" '
          BEGIN { FS = "\t"; printf "# %s\n", name }
          {
            d = strftime("%Y-%m-%d", $1)
            if (d != last) { printf "\n## %s\n\n", d; last = d }
            printf "- [%s](%s)\n", $2, $3
          }' "$f" > "$out/$name.md"
      done

      printf 'wrote %s markdown files to %s\n' "$#" "$out"
    '';
  };

  # ---------------------------------------------------------------------------
  # rss — refresh, then read.
  #
  # Sets the reader's hooks here rather than in home.sessionVariables: those go
  # through hm-session-vars.sh, which self-guards with __HM_SESS_VARS_SOURCED,
  # so a changed value stays invisible until a full logout (see packages.nix).
  #
  #   rss      refresh the 16 feeds, then open the reader
  #   rss -n   open the reader without refreshing
  # ---------------------------------------------------------------------------
  rss = pkgs.writeShellApplication {
    name = "rss";
    runtimeInputs = with pkgs; [sfeed curl coreutils sfeedNote];
    text = ''
      mkdir -p "$HOME/.sfeed/feeds"
      # sfeed_curses needs this file to exist before `r`/`a` can mark read.
      touch "$HOME/.sfeed/urls"

      export SFEED_URL_FILE="$HOME/.sfeed/urls"
      export SFEED_PIPER="${sfeedNote}/bin/sfeed_note"
      export SFEED_PLUMBER="''${BROWSER:-xdg-open}"
      export SFEED_PLUMBER_INTERACTIVE=0

      if [ "''${1:-}" != "-n" ]; then
        # A dead feed shouldn't keep you out of the reader.
        sfeed_update || printf '\n[rss] some feeds failed; opening anyway\n' >&2
      fi

      exec sfeed_curses "$HOME"/.sfeed/feeds/*
    '';
  };
in {
  home.packages = with pkgs; [
    sfeed # RSS/Atom → TSV, plus the curses reader
    rss
    sfeedMd
    sfeedNote
  ];

  # ---------------------------------------------------------------------------
  # ~/.sfeed/sfeedrc — generated; the feed list lives in this module.
  #
  # Export an OPML for a phone reader at any time with:
  #   sfeed_opml_export ~/.sfeed/sfeedrc > feeds.opml
  # ---------------------------------------------------------------------------
  home.file.".sfeed/sfeedrc".text = ''
    # Generated by modules/home-manager/rss.nix — edit the feed list there.

    sfeedpath="$HOME/.sfeed/feeds"
    maxjobs=8

    # sfeed's default fetch() hides the User-Agent and fails on any redirect
    # (`curl -L --max-redirs 0 -H "User-Agent:"`). Roughly half of these feeds
    # 403 or redirect under that, so follow redirects and send a real UA.
    fetch() {
    	curl -L -f -s -m 25 \
    		-H "User-Agent: Mozilla/5.0 (X11; Linux x86_64) sfeed" \
    		"$2" 2>/dev/null
    }

    feeds() {
    ${feedLines}
    }
  '';
}
