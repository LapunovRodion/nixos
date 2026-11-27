{
  inputs,
  lib,
  pkgs,
  ...
}:

let
  kbd = import ./keyboard-ru.nix { inherit lib; };
in
{
  imports = [ inputs.nixvim.homeModules.nixvim ];

  # --- neovim через nixvim: весь конфиг описан на nix, декларативно ---
  programs.nixvim = {
    enable = true;
    defaultEditor = true;
    nixpkgs.source = inputs.nixpkgs.outPath;
    viAlias = true;
    vimAlias = true;

    # ---- Тема: статичный синтаксис, фон от noctalia ----
    #
    # Раньше цвет редактора выводился из обоев: шаблон community/neovim
    # рендерил ~/.config/nvim/lua/matugen.lua с вызовом base16-colorscheme,
    # и это была та же линия, что у bat (theme = "ansi") и fzf (--color=16).
    # Не сработало, и причина структурная. В base16 восемь акцентных слотов,
    # а в Material You акцентных ролей четыре — primary, secondary, tertiary,
    # error. Остальные четыре слота шаблон брал из *_fixed_dim-вариантов,
    # которые в Material You совпадают с базовым цветом до хекса: base0D
    # (функции) = base0B (строки), base0E (ключевые слова) = base0A (типы).
    # Восемь слотов схлопывались в четыре цвета, а из этих четырёх primary
    # и secondary отличались на 3 единицы RGB. В итоге ключевые слова, типы,
    # функции и строки красились одним синим — на C# это видно особенно
    # хорошо. Развести дубли было бы мало: Material You выводит всю палитру
    # из одного цвета обоев, потолок здесь — три различимых акцента.
    #
    # Поэтому синтаксис фиксируем, а связь с обоями сохраняем через фон:
    # transparent_background отдаёт фон терминалу, а kitty noctalia красит
    # по-прежнему (см. programs.kitty ниже). Общий тон едет за картинкой,
    # читаемость кода от неё больше не зависит, и шва в паддингах kitty нет.
    #
    # integrations не перечисляем: default_integrations в модуле по умолчанию
    # true, и cmp, telescope, gitsigns, nvimtree, treesitter, which-key,
    # trouble, indent-blankline, lualine подхватываются сами.
    #
    # ВАЖНО: вместе с любым colorschemes.* нужен telescope.highlightTheme =
    # null, иначе вернётся старая беда с $BAT_THEME — см. блок telescope ниже.
    colorschemes.catppuccin = {
      enable = true;
      settings = {
        flavour = "mocha";
        transparent_background = true;
        term_colors = true;
      };
    };

    # Ссылки в комментариях не выделяем. Парсер `comment` (инъекция в тело
    # `///`) вешает на URL захват @string.special.url, а catppuccin красит его
    # голубым курсивом с подчёркиванием — groups/treesitter.lua:37. В доксигеновых
    # комментариях, где ссылка на MSDN стоит почти над каждым объявлением, это
    # рвёт текст полосами. Линкуем группу на @comment: цвет тогда едет за темой
    # сам, отдельный хекс держать не нужно.
    #
    # Именно highlightOverride, а не highlight: первый попадает в
    # extraConfigLuaPost, то есть ПОСЛЕ `colorscheme catppuccin`, второй — в Pre,
    # и тема его затрёт. custom_highlights самой catppuccin тоже не подходит:
    # она мержит группы через tbl_deep_extend("keep", …), и массив style из темы
    # возвращается назад целиком.
    #
    # @markup.link.url намеренно не трогаем — это ссылки в markdown, там
    # выделение уместно.
    highlightOverride."@string.special.url".link = "@comment";

    # gitsigns.linehl (см. plugins.gitsigns ниже) красит строки группами
    # GitSignsAddLn/ChangeLn/DeleteLn. Своих catppuccin для них не даёт, и
    # работают дефолты gitsigns: Add → DiffAdd (зелёный), Change → DiffChange
    # (СИНИЙ), Delete → DiffDelete (красный). Изменённая строка — это новый
    # код, её место рядом с добавленной, поэтому Change уводим в зелёный.
    # Красный остаётся за удалением: строк в буфере нет, он виден меткой в
    # signcolumn и в превью ханка (<leader>hp).
    highlightOverride.GitSignsChangeLn.link = "DiffAdd";

    # базовые опции редактора
    opts = {
      number = true;
      relativenumber = true;
      shiftwidth = 2;
      tabstop = 2;
      expandtab = true;
      smartindent = true;
      ignorecase = true;
      smartcase = true;
      termguicolors = true;
      scrolloff = 8;
      signcolumn = "yes";

      # История отмен переживает закрытие файла (~/.local/state/nvim/undo).
      undofile = true;
      # Заводские 4000 мс — задержка перед CursorHold, на ней висят подсветка
      # ссылок и всплывающая диагностика от LSP. 250 мс ощущается мгновенным.
      updatetime = 250;
      # Сколько ждать продолжения аккорда: столько живёт окно which-key.
      timeoutlen = 400;
      splitbelow = true;
      splitright = true;
      cursorline = true;
      # Перенос длинных строк выключен: в коде он ломает счёт строк глазами.
      wrap = false;
      # :q с несохранёнными правками спрашивает, а не отказывается молча.
      confirm = true;
      mouse = "a";

      # Normal и visual mode работают в русской раскладке: й = q, ц = w и так
      # далее (таблица — в home/keyboard-ru.nix). Insert mode langmap не
      # трогает вообще, русский текст набирается как обычно.
      langmap = kbd.langmap;

      # Обязателен в паре с langmap. Иначе перевод применяется ЕЩЁ РАЗ к тому,
      # что вернул пользовательский маппинг, и <leader>ff перестаёт открывать
      # Telescope. Заводское значение в neovim уже false, но пусть стоит явно —
      # опция ровно про этот случай.
      langremap = false;
    };

    globals.mapleader = " "; # leader = пробел

    # Системный буфер обмена вместо безымянного регистра: y/p работают с тем
    # же wl-copy, что и остальной wayland-десктоп. Провайдер объявлен явно,
    # иначе nixvim ищет xclip/xsel и в чистом wayland-сеансе не находит.
    # Сам wl-clipboard уже в systemPackages (modules/desktop.nix).
    clipboard = {
      register = "unnamedplus";
      providers.wl-copy.enable = true;
    };

    # Диагностика: сортировка по важности (ошибка выигрывает у подсказки на
    # той же строке) и рамка у всплывающего окна — в тон остальным окнам LSP.
    diagnostic.settings = {
      virtual_text = true;
      severity_sort = true;
      float.border = "rounded";
    };

    # ---- LSP: общее для ВСЕХ серверов ----
    #
    # Это новый модуль nixvim (`lsp.*`, поверх vim.lsp), а не legacy
    # `plugins.lsp.*` ниже. Разделение осознанное:
    #   * серверы остаются в legacy-модуле — он сам подмешивает им
    #     capabilities от nvim-cmp, и переписывать рабочее незачем;
    #   * а keymaps нужны ИМЕННО отсюда: они вешаются на событие LspAttach и
    #     потому срабатывают и для roslyn, которого поднимает не nixvim, а
    #     плагин roslyn.nvim. Кеймапы legacy-модуля до него не дотянулись бы.
    lsp = {
      # Подсказки типов и имён параметров прямо в тексте. Для C# это половина
      # смысла LSP: var и целевые типы иначе просто не видно.
      inlayHints.enable = true;

      # Те самые capabilities для серверов мимо legacy-модуля (roslyn).
      # Без них cmp не получит от сервера ни сниппетов, ни дорезолвки
      # документации. `*` — псевдосервер vim.lsp.config с общими значениями.
      servers."*".config.capabilities.__raw = "require('cmp_nvim_lsp').default_capabilities()";

      # Все клавиши пишутся ЛАТИНИЦЕЙ — в русской раскладке их подхватит
      # langmap выше (gd = пв, K = Л и так далее). См. комментарий к langmap.
      keymaps = [
        {
          key = "gd";
          lspBufAction = "definition";
          options.desc = "К определению";
        }
        {
          key = "gD";
          lspBufAction = "declaration";
          options.desc = "К объявлению";
        }
        {
          key = "gi";
          lspBufAction = "implementation";
          options.desc = "К реализации";
        }
        {
          key = "gt";
          lspBufAction = "type_definition";
          options.desc = "К определению типа";
        }
        {
          key = "gr";
          action = "<cmd>Telescope lsp_references<cr>";
          options.desc = "Использования";
        }
        {
          key = "K";
          lspBufAction = "hover";
          options.desc = "Документация";
        }

        {
          key = "<leader>rn";
          lspBufAction = "rename";
          options.desc = "Переименовать";
        }
        {
          key = "<leader>ca";
          lspBufAction = "code_action";
          options.desc = "Действия с кодом";
        }
        {
          key = "<leader>cf";
          action = "<cmd>lua require('conform').format({ lsp_format = 'fallback' })<cr>";
          options.desc = "Форматировать файл";
        }

        # vim.diagnostic.goto_next/goto_prev выпилены в neovim 0.11,
        # актуальный интерфейс — jump({ count = ... }).
        {
          key = "[d";
          action.__raw = "function() vim.diagnostic.jump({ count = -1, float = true }) end";
          options.desc = "Предыдущая диагностика";
        }
        {
          key = "]d";
          action.__raw = "function() vim.diagnostic.jump({ count = 1, float = true }) end";
          options.desc = "Следующая диагностика";
        }
      ];
    };

    plugins = {
      web-devicons.enable = true; # иконки для дерева/telescope
      nvim-tree.enable = true; # дерево файлов слева
      lualine.enable = true; # статусная строка
      render-markdown.enable = true; # markdown с форматированием прямо в буфере
      gitsigns = {
        enable = true; # git-пометки в gutter
        settings = {
          # Различия ВНУТРИ строки. Постоянно включённые, они красят каждую
          # изменённую строку целиком: на файле с большим диффом от текста
          # ничего не остаётся. Нужны точечно — `:Gitsigns toggle_word_diff`.
          word_diff = false;
          # Фон на всю изменённую строку, а не только метка в signcolumn:
          # видно прямо в коде, что тронуто. Строчный, а не пословный —
          # ровная полоса читается, крошево из word_diff нет.
          linehl = true;
          # Тот же бордюр, что у диагностических float'ов выше.
          preview_config.border = "rounded";
        };
      };

      comment.enable = true; # gcc — закомментить строку
      nvim-autopairs.enable = true; # авто-закрытие скобок
      nvim-surround.enable = true; # cs"' — поменять окружающие кавычки
      todo-comments.enable = true; # подсветка TODO/FIXME
      indent-blankline.enable = true;
      lspkind.enable = true; # иконки видов символов в меню cmp
      luasnip.enable = true; # движок сниппетов, нужен cmp ниже
      bufferline.enable = true; # строка буферов сверху

      # :Bdelete вместо штатного :bdelete. Разница ровно одна, но
      # существенная: штатный вместе с буфером закрывает и ОКНО, в котором
      # тот показан. При сплите или открытом дереве файлов раскладка
      # разъезжается на каждом закрытии вкладки. :Bdelete подставляет в
      # окно соседний буфер и оставляет геометрию как была.
      # Кеймапы — ниже, группа <leader>b.
      bufdelete.enable = true;

      # Прогресс LSP в углу. Не косметика: roslyn грузит solution десятки
      # секунд, и без индикатора это неотличимо от «ничего не работает».
      fidget.enable = true;

      # Список диагностик по проекту одним окном.
      trouble.enable = true;

      # lazygit прямо в редакторе — тот же, что по абревиатуре `lg` в fish.
      lazygit.enable = true;

      # Отдельное окно side-by-side: слева HEAD, справа рабочее дерево,
      # список изменённых файлов сбоку. Нужен там, где inline не годится —
      # когда ревьюится не ханк, а ветка или коммит целиком. Бинды —
      # группа <leader>g.
      diffview.enable = true;

      # Подсказки по хоткеям. spec задаёт НАЗВАНИЯ групп — без него вместо
      # них показываются безымянные «+prefix».
      which-key = {
        enable = true;
        settings.spec = [
          {
            __unkeyed-1 = "<leader>b";
            group = "Буферы";
          }
          {
            __unkeyed-1 = "<leader>f";
            group = "Поиск";
          }
          {
            __unkeyed-1 = "<leader>c";
            group = "Код";
          }
          {
            __unkeyed-1 = "<leader>d";
            group = ".NET";
          }
          {
            __unkeyed-1 = "<leader>g";
            group = "Git";
          }
          {
            __unkeyed-1 = "<leader>h";
            group = "Git-ханки";
          }
          {
            __unkeyed-1 = "<leader>x";
            group = "Диагностика";
          }
          {
            __unkeyed-1 = "<leader>r";
            group = "Рефакторинг";
          }
        ];
      };

      treesitter = {
        enable = true;
        # ОБЯЗАТЕЛЬНО: без явного highlight nvim-treesitter ставит парсеры, но
        # не включает подсветку — раньше конфиг именно этим и грешил, вся
        # раскраска шла от старого regex-синтаксиса.
        # Грамматики отдельно перечислять не нужно: nixvim по умолчанию
        # собирает allGrammars, там уже есть c_sharp, xml, latex, markdown.
        settings = {
          highlight.enable = true;
          indent.enable = true;
        };
      };

      telescope = {
        enable = true;

        # Гасим подсветку превью «под тему редактора». Опция highlightTheme
        # в модуле nixvim объявлена как `default = config.colorscheme`, и при
        # непустом значении модуль пишет в конфиг `let $BAT_THEME = '<схема>'`.
        # Переменная перебивает programs.bat (theme = "ansi") ровно внутри
        # telescope-превью — из-за этого Catppuccin отсюда когда-то и убрали.
        # Пока colorschemes.* не был включён, значение выходило пустым само
        # собой; теперь схема есть, поэтому гасим явно.
        highlightTheme = null;

        # Нативный фильтр на C: на дереве исходников .NET разница с
        # ванильным lua-матчером заметна глазом.
        extensions.fzf-native.enable = true;

        keymaps = {
          "<leader>ff" = {
            action = "find_files";
            options.desc = "Найти файл";
          };
          "<leader>fg" = {
            action = "live_grep";
            options.desc = "Поиск по содержимому";
          };
          "<leader>fb" = {
            action = "buffers";
            options.desc = "Буферы";
          };
          "<leader>fh" = {
            action = "help_tags";
            options.desc = "Справка";
          };
          "<leader>fd" = {
            action = "diagnostics";
            options.desc = "Диагностики проекта";
          };
          "<leader>fr" = {
            action = "resume";
            options.desc = "Повторить прошлый поиск";
          };
          "<leader>fs" = {
            action = "lsp_document_symbols";
            options.desc = "Символы файла";
          };
        };
      };

      # автодополнение
      cmp = {
        enable = true;
        autoEnableSources = true;
        settings = {
          sources = [
            { name = "nvim_lsp"; }
            { name = "luasnip"; }
            { name = "path"; }
            { name = "buffer"; }
          ];

          # Как cmp разворачивает сниппет. Без этого пункт дополнения от
          # roslyn вставится сырым текстом вида `${1:value}`: сервер шлёт
          # сниппеты, потому что cmp_nvim_lsp объявил их поддержку.
          snippet.expand = ''
            function(args)
              require('luasnip').lsp_expand(args.body)
            end
          '';

          # Без этого блока у меню автодополнения НЕТ клавиш вообще: cmp не
          # раздаёт пресет сам, и <CR>/<C-Space> просто ничего не делают.
          # `cmp` и `luasnip` — локальные переменные в сгенерированном
          # init.lua, поэтому обращаемся к ним напрямую.
          mapping.__raw = ''
            cmp.mapping.preset.insert({
              ['<C-b>'] = cmp.mapping.scroll_docs(-4),
              ['<C-f>'] = cmp.mapping.scroll_docs(4),
              ['<C-Space>'] = cmp.mapping.complete(),
              ['<C-e>'] = cmp.mapping.abort(),
              ['<CR>'] = cmp.mapping.confirm({ select = true }),
              ['<Tab>'] = cmp.mapping(function(fallback)
                local luasnip = require('luasnip')
                if cmp.visible() then
                  cmp.select_next_item()
                elseif luasnip.expand_or_locally_jumpable() then
                  luasnip.expand_or_jump()
                else
                  fallback()
                end
              end, { 'i', 's' }),
              ['<S-Tab>'] = cmp.mapping(function(fallback)
                local luasnip = require('luasnip')
                if cmp.visible() then
                  cmp.select_prev_item()
                elseif luasnip.locally_jumpable(-1) then
                  luasnip.jump(-1)
                else
                  fallback()
                end
              end, { 'i', 's' }),
            })
          '';
        };
      };

      # Форматирование одним фронтендом на все языки. lsp_format = fallback:
      # если для типа файла форматтер не задан, работает сам языковой сервер.
      conform-nvim = {
        enable = true;
        settings = {
          formatters_by_ft = {
            c = [ "clang-format" ];
            cpp = [ "clang-format" ];
            cs = [ "csharpier" ];
            nix = [ "nixfmt" ];
            lua = [ "stylua" ];
            sh = [ "shfmt" ];
            # Только лишние пустые строки в конце файла. trim_whitespace сюда
            # намеренно НЕ добавлен: в markdown два пробела на конце строки —
            # это перенос, и стричь их молча при сохранении нельзя.
            "_" = [ "trim_newlines" ];
          };
          format_on_save = {
            lsp_format = "fallback";
            # csharpier — обычное .NET-приложение, первый запуск в сессии
            # уходит на прогрев рантайма; заводских 500 мс ему не хватает.
            timeout_ms = 3000;
          };
        };
      };

      # LSP: подсветка ошибок + автодополнение по языкам.
      # Здесь именно legacy-модуль (`plugins.lsp`), он раздаёт своим серверам
      # capabilities от cmp. Кеймапы — выше, в `lsp.keymaps`.
      lsp = {
        enable = true;
        servers = {
          nixd.enable = true; # nix
          lua_ls.enable = true; # lua
          bashls.enable = true; # bash
          texlab.enable = true; # latex — в mymathlib на вход идут .tex с формулами

          # ---- C/C++ ----
          #
          # Пакет сервера — clang-tools, nixvim подставляет его сам по имени.
          # В нём же лежит clang-format, которым форматирует conform выше:
          # это единственный форматтер, которого нет в extraPackages, потому
          # что он приезжает вместе с языковым сервером.
          clangd = {
            enable = true;

            # Пакет уходит в КОНЕЦ PATH обёртки nvim, а не в начало. Смысл тот
            # же, что у dotnet: тулчейн живёт в devShell проекта, и если там
            # есть свой clang-tools — выигрывать должен он, чтобы clangd и
            # clang-format совпадали по версии с компилятором проекта.
            # Нет своего — работает этот.
            packageFallback = true;

            cmd = [
              "clangd"
              "--background-index" # индексирует проект целиком в фоне
              "--clang-tidy" # проверки clang-tidy прямо в диагностике
              "--completion-style=detailed"

              # Главный флаг всей этой затеи. По умолчанию clangd НЕ
              # спрашивает у компилятора из compile_commands.json, где лежат
              # его встроенные заголовки, а берёт пути, вшитые в него при
              # сборке. Красного экрана на #include <iostream> из-за этого не
              # будет: nixpkgs собирает clang-tools в паре со своим gcc, и
              # libstdc++ находится. Беда тоньше — находится ЧУЖОЙ, не тот,
              # что стоит в devShell проекта. Проверено на месте: проект,
              # приколоченный к gcc 14, без этого флага разбирается clangd по
              # заголовкам от gcc 15.3 из замыкания clang-tools. Ошибок ноль,
              # а расхождения в свежих <ranges>/<expected> — молча твои.
              # Глоб даёт clangd право спросить у любого драйвера из стора его
              # настоящие пути включения. Одной звёздочки на хеш хватает: `*`
              # здесь, в отличие от шелла, проходит и через слэши.
              "--query-driver=/nix/store/*/bin/*"
            ];
          };
        };
      };

      # ---- C# ----
      #
      # roslyn.nvim — обвязка над настоящим Roslyn LS от Microsoft (тем же,
      # что стоит за C# Dev Kit в VS Code). Пакет roslyn-ls плагин тянет в
      # PATH neovim сам, объявлять его в extraPackages не нужно.
      #
      # ВАЖНО: одновременно с ним нельзя включать `lsp.servers.roslyn_ls` —
      # на буфер сядут два одинаковых клиента, nixvim про это предупредит.
      #
      # ВАЖНО-2: roslyn-ls в nixpkgs собран с useDotnetFromEnv, то есть SDK
      # он берёт ИЗ PATH, а не носит с собой. В mymathlib .NET живёт только в
      # devShell флейка — отсюда плагин direnv ниже, без него сервер
      # поднимется, но solution не загрузит.
      roslyn = {
        enable = true;
        settings = {
          broad_search = true; # ищет .sln выше каталога открытого файла
          lock_target = true; # не перепрыгивает между решениями по ходу работы
          silent = true;
        };
      };

      # Обвязки вроде easy-dotnet.nvim здесь сознательно НЕТ. Она выглядит
      # уместной, но каждая её команда ходит по RPC в отдельный сервер
      # dotnet-easydotnet — .NET global tool, которого нет в nixpkgs; плагин
      # доставляет его сам, императивно, в ~/.dotnet/tools. Один бинарь вне
      # /nix/store и вне git ради трёх команд — размен неудачный, тем более
      # что заводскими настройками она поднимает ещё и свой Roslyn поверх
      # roslyn.nvim. Вместо неё — dotnet напрямую, см. extraConfigLua ниже.

      # direnv внутри редактора: nvim, запущенный не из подготовленного
      # шелла, всё равно увидит окружение из .envrc проекта. Ради этого всё
      # и затевалось — см. комментарий к roslyn выше.
      direnv = {
        enable = true;
        settings = {
          auto = 1;
          silent_load = 1; # иначе каждое переключение буфера пишет в :messages
        };
      };
    };

    # ---- .NET без плагина-обвязки ----
    #
    # dotnet запускается в терминальном сплите, цель ищется вверх по дереву
    # от ОТКРЫТОГО ФАЙЛА, а не от текущего каталога neovim: иначе команды
    # ломаются ровно тогда, когда редактор открыт из корня репозитория, а
    # правится файл где-то в src/.
    extraConfigLua = ''
      local function dotnet_term(cmd)
        vim.cmd("botright 15split")
        vim.cmd("terminal " .. cmd)
        vim.cmd("startinsert")
      end

      local function nearest(pattern)
        local from = vim.fs.dirname(vim.api.nvim_buf_get_name(0))
        if from == nil or from == "" then
          from = vim.fn.getcwd()
        end
        return vim.fs.find(function(name)
          return name:match(pattern) ~= nil
        end, { upward = true, path = from, type = "file" })[1]
      end

      -- Решение целиком, если оно есть: `dotnet build` по .sln собирает и
      -- библиотеку, и тесты разом. Одиночный .csproj — запасной вариант для
      -- проектов без решения.
      local function solution_or_project()
        return nearest("%.sln$") or nearest("%.slnx$") or nearest("%.csproj$")
      end

      _G.nixvim_dotnet = {
        build = function()
          local t = solution_or_project()
          if t then dotnet_term("dotnet build " .. vim.fn.shellescape(t)) end
        end,
        test = function()
          local t = solution_or_project()
          if t then dotnet_term("dotnet test " .. vim.fn.shellescape(t)) end
        end,
        restore = function()
          local t = solution_or_project()
          if t then dotnet_term("dotnet restore " .. vim.fn.shellescape(t)) end
        end,
        -- run умеет только проект: по решению dotnet не знает, что запускать.
        run = function()
          local t = nearest("%.csproj$")
          if t then dotnet_term("dotnet run --project " .. vim.fn.shellescape(t)) end
        end,
      }

      -- ---- C++: .h ↔ .cpp ----
      --
      -- switchSourceHeader — не стандартный метод LSP, а собственное
      -- расширение clangd, поэтому идёт голым запросом к клиенту, а не через
      -- vim.lsp.buf.*. Клиент ищется по имени: в буфере может сидеть не он
      -- один (например, ещё и typos-подобный сервер), а метод понимает
      -- только clangd.
      _G.nixvim_cpp = {
        switch_source_header = function()
          local client = vim.lsp.get_clients({ bufnr = 0, name = "clangd" })[1]
          if not client then
            vim.notify("clangd не подключён к этому буферу", vim.log.levels.WARN)
            return
          end
          client:request(
            "textDocument/switchSourceHeader",
            vim.lsp.util.make_text_document_params(0),
            function(err, result)
              if err or not result then
                vim.notify("Парный файл не найден", vim.log.levels.INFO)
                return
              end
              vim.cmd.edit(vim.uri_to_fname(result))
            end,
            0
          )
        end,
      }

      -- ---- Declutter: спрятать шум, не трогая файл ----
      --
      -- conceal прячет только отрисовку: буфер не меняется, сохранять нечего.
      -- Комментарии и ключевые слова — независимые флаги, чтобы можно было убрать
      -- документацию, оставив сигнатуры, и наоборот.
      local declutter_ns = vim.api.nvim_create_namespace("declutter")

      -- Атрибуты ищутся буквально: `[` и `]` — спецсимволы Lua-паттернов.
      local declutter_attrs = {
        "[[nodiscard]]",
        "[[maybe_unused]]",
        "[[likely]]",
        "[[unlikely]]",
      }

      -- Голые слова — только по границе (%f), иначе `inline` поймается внутри
      -- `newline`, а `constexpr` внутри `is_constexpr`.
      local declutter_words = {
        "constexpr",
        "consteval",
        "constinit",
        "noexcept",
        "inline",
      }

      -- Состояние по буферам: { comments = bool, words = bool }.
      local declutter_state = {}

      -- Разобрать буфер и вернуть парсер. Нужен обеим половинам: комментарии берутся
      -- запросом по дереву, а слова спрашивают у дерева, не внутри ли они строки.
      -- Без явного parse() дерева может не быть вовсе, и get_node вернёт nil.
      local function declutter_parse(buf)
        local ok, parser = pcall(vim.treesitter.get_parser, buf)
        if not ok or not parser then return nil end
        local trees = parser:parse()
        if not trees then return nil end
        return parser, trees
      end

      local function declutter_conceal(buf, row, col, end_col)
        vim.api.nvim_buf_set_extmark(buf, declutter_ns, row, col, {
          end_row = row,
          end_col = end_col,
          conceal = "",
        })
      end

      -- Комментарии берём у treesitter, а не регуляркой: иначе `//` внутри строки
      -- тоже уедет в невидимое, а многострочный /* */ наоборот не поймается.
      local function declutter_comments(buf)
        local parser, trees = declutter_parse(buf)
        if not parser then return end

        local ok_q, query = pcall(vim.treesitter.query.parse, parser:lang(), "(comment) @c")
        if not ok_q then return end

        for _, tree in ipairs(trees) do
          for _, node in query:iter_captures(tree:root(), buf, 0, -1) do
            local srow, scol, erow, ecol = node:range()
            local first = vim.api.nvim_buf_get_lines(buf, srow, srow + 1, false)[1] or ""

            if first:sub(1, scol):match("^%s*$") then
              -- Занимает строки целиком — убираем строки, иначе останутся пустые полосы.
              for row = srow, erow do
                vim.api.nvim_buf_set_extmark(buf, declutter_ns, row, 0, { conceal_lines = "" })
              end
            elseif srow == erow then
              -- Хвостовой после кода: гасим вместе с пробелами перед ним.
              local col = scol
              while col > 0 and first:sub(col, col):match("%s") do
                col = col - 1
              end
              declutter_conceal(buf, srow, col, ecol)
            end
          end
        end
      end

      -- Слово внутри строкового литерала или комментария — не ключевое слово, а
      -- текст. Отличить их регуляркой нельзя, поэтому спрашиваем у treesitter.
      local function declutter_is_text(buf, row, col)
        local ok, node = pcall(vim.treesitter.get_node, { bufnr = buf, pos = { row, col } })
        if not ok or not node then return false end
        local kind = node:type()
        return kind:find("string") ~= nil or kind:find("comment") ~= nil or kind:find("char") ~= nil
      end

      local function declutter_keywords(buf)
        declutter_parse(buf)

        for row, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
          local hits = {}

          for _, attr in ipairs(declutter_attrs) do
            local init = 1
            while true do
              local s, e = line:find(attr, init, true)
              if not s then break end
              hits[#hits + 1] = { s, e }
              init = e + 1
            end
          end

          for _, word in ipairs(declutter_words) do
            local init = 1
            while true do
              local s, e = line:find("%f[%w_]" .. word .. "%f[^%w_]", init)
              if not s then break end
              hits[#hits + 1] = { s, e }
              init = e + 1
            end
          end

          for _, hit in ipairs(hits) do
            if not declutter_is_text(buf, row - 1, hit[1] - 1) then
              -- Съедаем пробелы справа, чтобы `[[nodiscard]] constexpr bool`
              -- схлопнулось в `bool`, а не в `   bool`.
              local stop = hit[2]
              while stop < #line and line:sub(stop + 1, stop + 1) == " " do
                stop = stop + 1
              end
              declutter_conceal(buf, row - 1, hit[1] - 1, stop)
            end
          end
        end
      end

      local function declutter_apply(buf)
        vim.api.nvim_buf_clear_namespace(buf, declutter_ns, 0, -1)

        local st = declutter_state[buf]
        if not st then return end
        if st.comments then declutter_comments(buf) end
        if st.words then declutter_keywords(buf) end
      end

      _G.nixvim_declutter = {
        toggle = function(what)
          local buf = vim.api.nvim_get_current_buf()
          local st = declutter_state[buf] or { comments = false, words = false }

          if what == "off" then
            st.comments, st.words = false, false
          elseif what == "comments" then
            st.comments = not st.comments
          elseif what == "words" then
            st.words = not st.words
          else
            -- all: включить оба, а если уже оба — выключить.
            local on = not (st.comments and st.words)
            st.comments, st.words = on, on
          end

          local any = st.comments or st.words
          declutter_state[buf] = any and st or nil

          -- 3 — прятать полностью, без замены символом. concealcursor без "n":
          -- под курсором строка видна как есть, иначе её не отредактировать.
          vim.wo.conceallevel = any and 3 or 0
          vim.wo.concealcursor = any and "nc" or ""

          local group = vim.api.nvim_create_augroup("declutter_" .. buf, { clear = true })
          if any then
            vim.api.nvim_create_autocmd({ "TextChanged", "InsertLeave" }, {
              group = group,
              buffer = buf,
              callback = function() declutter_apply(buf) end,
            })
            vim.api.nvim_create_autocmd("BufWipeout", {
              group = group,
              buffer = buf,
              callback = function() declutter_state[buf] = nil end,
            })
          end

          declutter_apply(buf)
        end,
      }

      vim.api.nvim_create_user_command("Declutter", function(opts)
        _G.nixvim_declutter.toggle(opts.args ~= "" and opts.args or "all")
      end, {
        nargs = "?",
        complete = function()
          return { "comments", "words", "all", "off" }
        end,
        desc = "Скрыть комментарии / ключевые слова",
      })
    '';

    # Контекстное меню по ПКМ (nvzone/menu). volt — его UI-библиотека,
    # minty — пипетка для пункта «Color Picker» из стандартного меню.
    extraPlugins = with pkgs.vimPlugins; [
      nvzone-volt
      nvzone-menu
      nvzone-minty
    ];

    # Форматтеры для conform выше. Языковые серверы сюда НЕ добавляются:
    # их пакеты nixvim подставляет сам по plugins.lsp.servers.*.
    # По той же причине здесь нет clang-format: он лежит в clang-tools,
    # который уже приехал вместе с сервером clangd (см. plugins.lsp.servers).
    extraPackages = with pkgs; [
      csharpier
      nixfmt
      stylua
      shfmt
    ];

    # горячие клавиши
    keymaps = [
      # ---- Переходы между окнами ----
      #
      # Сокращения к <C-w>h и компании. Нужны не только ради дерева: снизу
      # открывается терминал dotnet, сбоку — список Trouble, и выбираться
      # оттуда штатным аккордом каждый раз утомительно.
      #
      # Раскладка тут ни при чём: Ctrl-сочетания чинит xkb (home/xkb), а не
      # langmap, поэтому Ctrl+р работает так же, как Ctrl+h.
      {
        key = "<C-h>";
        action = "<C-w>h";
        options.desc = "Окно слева";
      }
      {
        key = "<C-j>";
        action = "<C-w>j";
        options.desc = "Окно снизу";
      }
      {
        key = "<C-k>";
        action = "<C-w>k";
        options.desc = "Окно сверху";
      }
      {
        key = "<C-l>";
        action = "<C-w>l";
        options.desc = "Окно справа";
      }

      # Выход из терминального режима. ИМЕННО двойной Esc, а не одиночный:
      # одиночный сломал бы lazygit, который открывается тем же терминалом и
      # сам использует Esc для возврата на шаг назад. После <Esc><Esc>
      # работают обычные <C-h>/<C-j> выше.
      {
        mode = "t";
        key = "<Esc><Esc>";
        action = "<C-\\><C-n>";
        options.desc = "Выйти из терминала";
      }

      # ---- Меню по ПКМ ----
      # Сначала штатный <RightMouse> ставит курсор туда, где кликнули, —
      # иначе «К определению» сработает для слова под старым курсором.
      # В дереве файлов открывается его собственное меню.
      {
        mode = [
          "n"
          "v"
        ];
        key = "<RightMouse>";
        action.__raw = ''
          function()
            require("menu.utils").delete_old_menus()
            vim.cmd.exec([["normal! \<RightMouse>"]])
            local buf = vim.api.nvim_win_get_buf(vim.fn.getmousepos().winid)
            local menu = vim.bo[buf].ft == "NvimTree" and "nvimtree" or "default"
            require("menu").open(menu, { mouse = true })
          end
        '';
        options.desc = "Контекстное меню";
      }

      # ---- Дерево файлов ----
      {
        key = "<leader>e";
        action = "<cmd>NvimTreeToggle<cr>";
        options.desc = "Дерево файлов";
      }
      # Открыть дерево и сразу встать на файл, который правишь. Без этого
      # дерево открывается там, где его закрыли, и текущий файл приходится
      # искать глазами.
      {
        key = "<leader>o";
        action = "<cmd>NvimTreeFindFile<cr>";
        options.desc = "Показать файл в дереве";
      }

      {
        key = "<leader>gg";
        action = "<cmd>LazyGit<cr>";
        options.desc = "LazyGit";
      }

      # Diffview — ревью side-by-side. Остальные его режимы биндов не
      # получили, набираются командой: `:DiffviewOpen main...HEAD` (ТРИ
      # точки — дифф от точки расхождения, то же, что показывает pull
      # request), `:DiffviewFileHistory %`, `:DiffviewClose`.
      {
        key = "<leader>gd";
        action = "<cmd>DiffviewOpen<cr>";
        options.desc = "Diffview: рабочее дерево";
      }

      # Буферы
      {
        key = "<S-h>";
        action = "<cmd>BufferLineCyclePrev<cr>";
        options.desc = "Предыдущий буфер";
      }
      {
        key = "<S-l>";
        action = "<cmd>BufferLineCycleNext<cr>";
        options.desc = "Следующий буфер";
      }

      # Закрыть вкладку из строки буферов сверху. Именно :Bdelete, а не
      # :bdelete — почему, расписано у bufdelete.enable выше.
      #
      # Заглавная D — с восклицательным знаком: закрывает, ВЫБРОСИВ
      # несохранённые правки. Без него :Bdelete на грязном буфере просто
      # ругается «No write since last change», и это правильно: терять
      # написанное по опечатке в хоткее не должно быть легко.
      {
        key = "<leader>bd";
        action = "<cmd>Bdelete<cr>";
        options.desc = "Закрыть буфер";
      }
      {
        key = "<leader>bD";
        action = "<cmd>Bdelete!<cr>";
        options.desc = "Закрыть буфер, отбросив правки";
      }
      # Разгрести строку буферов, когда их набралось два десятка.
      {
        key = "<leader>bo";
        action = "<cmd>BufferLineCloseOthers<cr>";
        options.desc = "Закрыть все, кроме текущего";
      }

      # Диагностика списком
      {
        key = "<leader>xx";
        action = "<cmd>Trouble diagnostics toggle<cr>";
        options.desc = "Диагностики";
      }
      {
        key = "<leader>xq";
        action = "<cmd>Trouble qflist toggle<cr>";
        options.desc = "Quickfix";
      }

      # .NET — обёртки из extraConfigLua выше
      {
        key = "<leader>db";
        action.__raw = "function() _G.nixvim_dotnet.build() end";
        options.desc = "Собрать решение";
      }
      {
        key = "<leader>dt";
        action.__raw = "function() _G.nixvim_dotnet.test() end";
        options.desc = "Прогнать тесты";
      }
      {
        key = "<leader>dr";
        action.__raw = "function() _G.nixvim_dotnet.run() end";
        options.desc = "Запустить проект";
      }
      {
        key = "<leader>dR";
        action.__raw = "function() _G.nixvim_dotnet.restore() end";
        options.desc = "Restore";
      }

      # C++ — обёртка из extraConfigLua выше. Группа <leader>c («Код») в
      # which-key уже объявлена, новую заводить не нужно.
      {
        key = "<leader>ch";
        action.__raw = "function() _G.nixvim_cpp.switch_source_header() end";
        options.desc = "Заголовок ↔ реализация";
      }

      # Declutter — обёртка из extraConfigLua выше. Флаги независимые: можно
      # убрать документацию, оставив сигнатуры, и наоборот.
      {
        key = "<leader>cc";
        action.__raw = "function() _G.nixvim_declutter.toggle('comments') end";
        options.desc = "Скрыть комментарии";
      }
      {
        key = "<leader>ck";
        action.__raw = "function() _G.nixvim_declutter.toggle('words') end";
        options.desc = "Скрыть ключевые слова";
      }
      {
        key = "<leader>cd";
        action.__raw = "function() _G.nixvim_declutter.toggle('all') end";
        options.desc = "Скрыть и то, и другое";
      }

      # Git-ханки (gitsigns)
      {
        key = "]c";
        action = "<cmd>Gitsigns next_hunk<cr>";
        options.desc = "Следующий ханк";
      }
      {
        key = "[c";
        action = "<cmd>Gitsigns prev_hunk<cr>";
        options.desc = "Предыдущий ханк";
      }
      # Ханк плавающим окном, а не в самом буфере: текст под ним остаётся
      # читаемым. Стейдж и откат биндов не имеют — это работа LazyGit
      # (<leader>gg); поштучно — `:Gitsigns stage_hunk` / `reset_hunk`.
      {
        key = "<leader>hp";
        action = "<cmd>Gitsigns preview_hunk<cr>";
        options.desc = "Показать ханк";
      }
    ];
  };
}
