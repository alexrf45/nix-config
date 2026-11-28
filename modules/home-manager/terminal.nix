{...}: {
  # -----------------------------------------------------------------------
  # kitty — GPU terminal, gruvbox-material palette (github.com/sainnhe/gruvbox-material),
  # matching the neovim gruvbox-material theme.
  # -----------------------------------------------------------------------
  programs.kitty = {
    enable = true;

    font = {
      name = "Iosevka Nerd Font Mono";
      size = 14;
    };

    settings = {
      scrollback_lines = 20000;
      copy_on_select = "clipboard";
      window_padding_width = 4;
      hide_window_decorations = "yes";
      confirm_os_window_close = 0;
      enable_audio_bell = "no";

      # gruvbox-material (dark, medium / material fg) — hexes from the upstream
      # palette in autoload/gruvbox_material.vim; bg = nvim bg0 (#282828)
      background = "#282828";
      foreground = "#d4be98";

      cursor = "#d4be98";
      cursor_text_color = "#282828";
      url_color = "#7daea3";

      selection_background = "#45403d";
      selection_foreground = "#d4be98";

      # normal — upstream maps :terminal black to bg5, white to fg0
      color0 = "#5a524c"; # black
      color1 = "#ea6962"; # red
      color2 = "#a9b665"; # green
      color3 = "#d8a657"; # yellow
      color4 = "#7daea3"; # blue
      color5 = "#d3869b"; # magenta
      color6 = "#89b482"; # cyan
      color7 = "#d4be98"; # white

      # bright — gruvbox-material defines no brighter accents, so these repeat
      # the normal set; only black/white move up a step (grey1, fg1)
      color8 = "#928374"; # bright black
      color9 = "#ea6962"; # bright red
      color10 = "#a9b665"; # bright green
      color11 = "#d8a657"; # bright yellow
      color12 = "#7daea3"; # bright blue
      color13 = "#d3869b"; # bright magenta
      color14 = "#89b482"; # bright cyan
      color15 = "#ddc7a1"; # bright white

      active_tab_foreground = "#282828";
      active_tab_background = "#7daea3";
      inactive_tab_foreground = "#d4be98";
      inactive_tab_background = "#32302f";
      active_border_color = "#7daea3";
      inactive_border_color = "#32302f";
      bell_border_color = "#d8a657";
    };
  };
}
