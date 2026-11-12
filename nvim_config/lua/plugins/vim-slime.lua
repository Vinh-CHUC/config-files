return {
    'jpalardy/vim-slime',
    config = function()
        vim.g.slime_target = "zellij"
        vim.g.slime_python_ipython = 0
        vim.g.slime_haskell_ghci_add_let = 0
        vim.g.slime_default_config = {
            session_id = "current",
            relative_pane = "right",
            relative_move_back = "left"
        }
        vim.g.slime_dont_ask_default = 1
        vim.g.slime_bracketed_paste = 1

        ---@param path string absolute path
        ---@return string path relative to the git root (or cwd); unchanged if outside it
        local function rel(path)
            local root = vim.fs.root(0, '.git') or vim.fn.getcwd()
            return vim.fs.relpath(root, path) or path
        end

        ---@param msg string
        local function warn(msg)
            vim.notify('slime ref: ' .. msg, vim.log.levels.WARN)
        end

        ---@return string? path of the neo-tree node under the cursor; warns and returns nil if none
        local function tree_node_path()
            local source = vim.b.neo_tree_source
            local state = source and require('neo-tree.sources.manager').get_state(source)
            local node = state and state.tree and state.tree:get_node()
            if not node then return warn('no neo-tree node under cursor') end
            return node.path
        end

        ---@return string? e.g. "src/a.py:L10-L20" or "src/a.py:L10"; warns and returns nil for unnamed buffers
        ---Outside visual mode `v` is the cursor, so this is the current line.
        local function file_range()
            local name = vim.api.nvim_buf_get_name(0)
            if name == '' then return warn('buffer has no file name') end
            local l1, l2 = vim.fn.line('v'), vim.fn.line('.')
            local lo, hi = math.min(l1, l2), math.max(l1, l2)
            local range = lo == hi and ('L' .. lo) or ('L%d-L%d'):format(lo, hi)
            return ('%s:%s'):format(rel(name), range)
        end

        -- Sends "@<ref> " to the slime target: tree node path, or file + line(s)
        local function send_ref()
            local ref
            if vim.bo.filetype == 'neo-tree' then
                local path = tree_node_path()
                ref = path and rel(path)
            else
                ref = file_range()
            end
            -- Leave visual mode synchronously (after the ref is computed, before the send)
            if vim.fn.mode():match('^[vV\22]') then
                vim.cmd.normal({ vim.keycode('<Esc>'), bang = true })
            end
            if ref then vim.fn['slime#send']('@' .. ref .. ' ') end
        end

        vim.keymap.set({ 'n', 'x' }, '<leader>F', send_ref, { remap = false, desc = 'Slime: send @file:lines / tree node' })
        vim.keymap.set('x', 'ff', '<Plug>SlimeRegionSend', { remap = false })
        vim.keymap.set('n', 'ff', '<Plug>SlimeParagraphSend', { remap = false })
    end
}
