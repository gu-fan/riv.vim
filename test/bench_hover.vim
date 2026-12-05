" Run: vim -Nu NONE -i NONE -n -es -S test/bench_hover.vim
" Then: RIV_BENCH_MODE=compare vim -Nu NONE -i NONE -n -es -S test/bench_hover.vim
set nocompatible nomore noswapfile noundofile hidden
let s:root = fnamemodify(expand('<sfile>:p'), ':h:h')
execute 'set runtimepath^=' . fnameescape(s:root)
if !empty($RIV_BENCH_RUNTIME)
    execute 'set runtimepath^=' . fnameescape($RIV_BENCH_RUNTIME)
endif
execute 'cd ' . fnameescape(s:root)
let g:riv_projects = [{'path': s:root, 'name': 'bench'}]
runtime plugin/riv.vim
let s:dir = empty($RIV_BENCH_DIR) ? '/tmp/riv_bench_hover_baseline' : $RIV_BENCH_DIR
let s:mode = empty($RIV_BENCH_MODE) ? 'baseline' : $RIV_BENCH_MODE
let s:log = ['mode=' . s:mode . ' repeats=3 (ms, includes cursor/loop)']
call mkdir(s:dir, 'p')

fun! s:reset(text, modified)
    enew!
    setlocal buftype= foldmethod=manual synmaxcol=3000
    call setline(1, a:text)
    let &l:modified = a:modified
    if exists('*riv#link#clear_hover')
        call riv#link#clear_hover()
    else
        2match none
    endif
endfun

fun! s:walk(count, width)
    let t = reltime()
    for i in range(a:count)
        call cursor(1, 1 + i % a:width)
        call riv#link#hi_hover()
    endfor
    return reltimefloat(reltime(t)) * 1000
endfun

fun! s:bench(name, text, modified, count, width)
    let times = []
    for repeat in range(3)
        call s:reset(a:text, a:modified)
        call assert_equal(a:modified, &modified)
        call add(times, s:walk(a:count, a:width))
    endfor
    let median = sort(copy(times), 'f')[1]
    call add(s:log, printf('%s median=%.3f samples=%s', a:name, median, string(times)))
endfun

fun! s:snapshot()
    let snapshot = []
    for modified in [0, 1]
        for text in ['README.rst tail', 'missing-hover.rst tail',
                    \ 'https://example.com tail', '`two words`_ tail',
                    \ ':doc:`README` tail', '.. _target: README.rst',
                    \ '- TODO work', 'ordinary words', '中文 README.rst tail']
            call s:reset(text, modified)
            for col in range(1, strlen(text))
                call cursor(1, col)
                call riv#link#hi_hover()
                let match = matcharg(2)
                let pattern = match[1]
                let bgn = empty(pattern) ? -1 : str2nr(matchstr(pattern, '\\%>\zs\d\+')) + 1
                let end = empty(pattern) ? -1 : str2nr(matchstr(pattern, '\\%<\zs\d\+')) - 1
                call add(snapshot, [modified, text, col, match, bgn, end])
            endfor
        endfor
    endfor
    return snapshot
endfun

try
    if index(['baseline', 'compare'], s:mode) < 0
        throw 'Invalid mode'
    endif
    let s:snapshot = s:snapshot()
    let s:baseline = s:dir . '/snapshot.json'
    if s:mode == 'baseline'
        if filereadable(s:baseline)
            throw 'Baseline already exists; choose another RIV_BENCH_DIR'
        endif
        call writefile([json_encode(s:snapshot)], s:baseline)
    else
        call writefile([json_encode(s:snapshot)], s:dir . '/compare-snapshot.json')
        call assert_equal(json_decode(join(readfile(s:baseline), '')), s:snapshot, 'hover snapshot')
    endif
    call add(s:log, 'snapshot entries=' . len(s:snapshot))
    for size in [80, 1000, 10000]
        call s:bench('valid_move_' . size, 'https://example.com/' . repeat('x', size-20), 1, 200, 18)
        call s:bench('plain_move_' . size, repeat('word ', size/5), 1, 200, min([200, size]))
    endfor
    for modified in [0, 1]
        call s:bench('local_modified_' . modified, 'README.rst', modified, 1000, 1)
    endfor
    call s:bench('invalid_move', 'missing-hover.rst', 1, 1000, 16)
    let s:times = []
    for repeat in range(3)
        call s:reset('README.rst', 0)
        let s:first = bufnr()
        vnew
        call s:reset('missing-hover.rst', 0)
        let s:second = bufnr()
        let s:t = reltime()
        for i in range(100)
            wincmd p
            call cursor(1, 3)
            call riv#link#hi_hover()
        endfor
        call add(s:times, reltimefloat(reltime(s:t))*1000)
        close!
        execute 'buffer ' . s:first
        execute 'buffer ' . s:second
        call riv#link#hi_hover()
    endfor
    call add(s:log, printf('switch_win_buf median=%.3f samples=%s', sort(copy(s:times), 'f')[1], string(s:times)))
    if s:mode == 'compare'
        call s:reset('README.rst', 0)
        let s:valid = bufnr()
        call riv#link#hi_hover()
        enew!
        call setline(1, 'missing-hover.rst')
        setlocal nomodified
        call riv#link#hi_hover()
        call assert_equal(g:riv_file_link_invalid_hl, matcharg(2)[0], 'same window new buffer')
        execute 'buffer ' . s:valid
        call riv#link#hi_hover()
        call assert_equal('IncSearch', matcharg(2)[0], 'same window return buffer')
        vnew
        call setline(1, 'missing-hover.rst')
        setlocal nomodified
        call riv#link#hi_hover()
        call assert_equal(g:riv_file_link_invalid_hl, matcharg(2)[0], 'second window')
        wincmd p
        call riv#link#hi_hover()
        call assert_equal('IncSearch', matcharg(2)[0], 'first window')
        wincmd p
        call assert_equal(g:riv_file_link_invalid_hl, matcharg(2)[0], 'second window retains own match')
        close!
        2match none
        call riv#link#hi_hover()
        call assert_equal('IncSearch', matcharg(2)[0], 'external match clear')
        call s:reset('README.rst', 0)
        call riv#buf_load_aug()
        call cursor(1, 3)
        call riv#link#hi_hover()
        call assert_equal('IncSearch', matcharg(2)[0])
        split
        wincmd p
        call assert_equal(['', ''], matcharg(2), 'WinLeave clears 2match')
        call riv#link#hi_hover()
        call assert_equal('IncSearch', matcharg(2)[0], 'return to window restores match')
        close!
        call setline(1, 'plain text')
        call riv#link#hi_hover()
        call assert_equal(['', ''], matcharg(2), 'changedtick invalidates')
        call s:reset('https://example.com/' . repeat('x', 10000), 0)
        call riv#link#hi_hover()
        call assert_equal(['', ''], matcharg(2), 'long line skipped')
        let g:riv_link_hover_maxcol = 100
        call s:reset('https://example.com/' . repeat('x', 80), 0)
        call riv#link#hi_hover()
        call assert_equal('IncSearch', matcharg(2)[0], 'threshold inclusive')
        call setline(1, getline(1) . 'x')
        call riv#link#hi_hover()
        call assert_equal(['', ''], matcharg(2), 'threshold exceeded clears old match')
        unlet g:riv_link_hover_maxcol
        setlocal synmaxcol=50
        call riv#link#hi_hover()
        call assert_equal(['', ''], matcharg(2), 'synmaxcol caps threshold')
        setlocal synmaxcol=0
        call riv#link#hi_hover()
        call assert_equal('IncSearch', matcharg(2)[0], 'zero synmaxcol uses 5000')
        let s:fixtures = s:dir . '/fixtures-' . getpid()
        call mkdir(s:fixtures, 'p')
        for kind in ['file', 'directory', '中文']
            if kind == '中文'
                let g:riv_unicode_ref_name = 1
                call riv#ptn#init()
            endif
            let s:file = fnamemodify(s:fixtures . '/' . kind . (kind == 'directory' ? '/' : '.rst'), ':p')
            call s:reset(s:file, 1)
            call riv#link#hi_hover()
            call assert_equal(g:riv_file_link_invalid_hl, matcharg(2)[0], 'missing ' . kind)
            if kind == 'directory'
                call mkdir(s:file, 'p')
            else
                call writefile([], s:file)
            endif
            call riv#link#hi_hover()
            call assert_equal(g:riv_file_link_invalid_hl, matcharg(2)[0], 'negative probe TTL ' . kind)
            call riv#link#clear_hover()
            call riv#link#hi_hover()
            call assert_equal(g:riv_file_link_invalid_hl, matcharg(2)[0], 'path probe reused ' . kind)
            sleep 550m
            call riv#link#hi_hover()
            call assert_equal('IncSearch', matcharg(2)[0], 'TTL refresh created ' . kind)
            call assert_equal(0, rename(s:file, substitute(s:file, '/$', '', '') . '.moved'))
            call riv#link#hi_hover()
            call assert_equal('IncSearch', matcharg(2)[0], 'positive probe TTL ' . kind)
            sleep 550m
            call riv#link#hi_hover()
            call assert_equal(g:riv_file_link_invalid_hl, matcharg(2)[0], 'TTL refresh removed ' . kind)
        endfor
        for i in range(130)
            call s:reset(s:fixtures . '/missing-' . i . '.rst', 1)
            call riv#link#hi_hover()
            call assert_equal(g:riv_file_link_invalid_hl, matcharg(2)[0], 'probe capacity rollover')
        endfor
        call add(s:log, 'regressions=window/buffer/changedtick/external-match/threshold/file-directory-Chinese-TTL passed')
    endif
    call assert_equal('', v:errmsg)
catch
    call add(v:errors, v:exception . ' at ' . v:throwpoint)
endtry
call extend(s:log, v:errors)
call add(s:log, 'errors=' . len(v:errors))
call writefile(s:log, s:dir . '/' . s:mode . '.log')
if !empty(v:errors)
    cquit
endif
qa!
