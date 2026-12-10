local map = vim.keymap.set
local nmap = function(lhs, rhs, opts)
  map('n', lhs, rhs, opts)
end

-- <Space> を何もしないキーに（leader との競合防止）
map('n', '<Space>', '<Nop>', { noremap = true })

-- ターミナルモードで Esc でノーマルモードに
map('t', '<Esc>', '<C-\\><C-n>', { noremap = true })

-- 論理行と物理行の移動を入れ替え
map('n', 'j', 'gj', { noremap = true })
map('n', 'k', 'gk', { noremap = true })
map('v', 'j', 'gj', { noremap = true })
map('v', 'k', 'gk', { noremap = true })
map('n', '<Down>', 'gj', { noremap = true })
map('n', '<Up>', 'gk', { noremap = true })
map('n', 'gj', 'j', { noremap = true })
map('n', 'gk', 'k', { noremap = true })

-- インサートモード中の移動を Emacs 風に
map('i', '<C-f>', '<Right>', { noremap = true })
map('i', '<C-b>', '<Left>', { noremap = true })
map('i', '<C-p>', '<Up>', { noremap = true })
map('i', '<C-n>', '<Down>', { noremap = true })

-- ウィンドウ移動
nmap('<C-h>', '<C-w>h')
nmap('<C-j>', '<C-w>j')
nmap('<C-l>', '<C-w>l')

-- バッファ移動
-- 診断の表示は L から ;e に移動した (2026-12-10 から移行期間)
-- TODO: 手が慣れたら案内を削除し、':bnext<CR>' のマッピングに戻す
nmap('<S-l>', function()
  local row = vim.api.nvim_win_get_cursor(0)[1] - 1
  local has_diagnostic = #vim.diagnostic.get(0, { lnum = row }) > 0
  local ok, err = pcall(vim.cmd.bnext)
  if not ok then
    vim.notify((tostring(err):gsub('^Vim%(%w+%):', '')), vim.log.levels.ERROR)
    return
  end
  if has_diagnostic then
    vim.notify('診断の表示は ;e に移動しました (L はバッファ移動です)', vim.log.levels.WARN)
  end
end)
nmap('<S-h>', ':bprevious<CR>')

-- インデント維持
map('v', '<', '<gv')
map('v', '>', '>gv')

-- 検索ハイライト解除
-- <C-l> をウィンドウ移動に使っているので、0.13 の複数カーソルもここで解除する
local multicursor_ns = vim.api.nvim_create_namespace('nvim.multicursor')
map('n', '<Esc><Esc>', function()
  vim.cmd.nohlsearch()
  vim.api.nvim_buf_clear_namespace(0, multicursor_ns, 0, -1)
end, { noremap = true, silent = true })

-- 検索時に画面中央に
nmap('n', 'nzz')
nmap('N', 'Nzz')
nmap('*', '*zz')
nmap('#', '#zz')

-- Split window
map('n', 'vs', ':vsplit<CR><C-w>w', { noremap = true })

-- New tab
map('n', 'te', ':tabedit', { noremap = true })
map('n', 'gb', 'gT', { noremap = true })

-- va" を vi2" に
for _, quote in ipairs { '"', "'", '`' } do
  map({ 'x', 'o' }, 'a' .. quote, '2i' .. quote)
end

-- インサートモードで直前に打った文字列を大文字に
vim.keymap.set('i', '<C-l>', function()
  local line = vim.fn.getline('.')
  local col = vim.fn.getpos('.')[3]
  local substring = line:sub(1, col - 1)
  local result = vim.fn.matchstr(substring, [[\v<(\k(<)@!)*$]])
  return '<C-w>' .. result:upper()
end, { expr = true })

-- ファイルパスをクリップボードにコピー
nmap('<leader>Y', function()
  local path = vim.fn.expand('%:p')
  vim.fn.setreg('+', path)
  vim.notify('Copied: ' .. path, vim.log.levels.INFO)
end, { desc = 'Copy full file path to clipboard' })

nmap('<leader>y', function()
  local full_path = vim.fn.expand('%:p')
  local git_root = vim.fn.systemlist('git rev-parse --show-toplevel')[1]
  local final_path = full_path
  if git_root and vim.v.shell_error == 0 then
    local git_root_normalized = git_root:gsub('/$', '')
    if full_path:find(git_root_normalized, 1, true) == 1 then
      final_path = full_path:sub(#git_root_normalized + 2)
    end
  end
  vim.fn.setreg('+', final_path)
  vim.notify('Copied: ' .. final_path, vim.log.levels.INFO)
end, { desc = 'Copy Git-relative or full file path to clipboard' })

-- LSP キーマップ（LspAttach 時に設定）
vim.api.nvim_create_autocmd('LspAttach', {
  callback = function(args)
    local opts = { buffer = args.buf }
    map('n', 'K', vim.lsp.buf.hover, opts)
    map('n', ';e', vim.diagnostic.open_float, opts)
    map('n', '<C-k>', vim.lsp.buf.signature_help, opts)
    map('n', ';d', vim.lsp.buf.definition, opts)
    map('n', ';i', '<Cmd>Telescope lsp_implementations<CR>', opts)
    map('n', ';t', '<Cmd>Telescope lsp_type_definitions<CR>', opts)
    map('n', ';r', '<Cmd>Telescope lsp_references<CR>', opts)
    map('n', ';a', vim.lsp.buf.code_action, opts)
    map('n', '<leader>rn', vim.lsp.buf.rename, opts)
    -- 診断の一覧は <leader>fd に移動した (2026-12-10 から移行期間)
    -- TODO: 手が慣れたら削除し、zq を 0.13 の複数カーソルの zq{motion} に空ける
    map('n', 'zq', function()
      vim.notify(
        '診断の一覧は <leader>fd に移動しました (zq は移行期間の後に削除します)',
        vim.log.levels.WARN
      )
      vim.cmd('Telescope diagnostics')
    end, opts)
  end,
})
