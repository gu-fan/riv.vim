" Run: vim -Nu NONE -i NONE -n -es -S test/bench_fold.vim
" Compare: RIV_BENCH_MODE=compare vim -Nu NONE -i NONE -n -es -S test/bench_fold.vim
" RIV_BENCH_DIR overrides the output directory; baseline files are never overwritten.
set nocompatible nomore noswapfile noundofile
let s:root = fnamemodify(expand('<sfile>:p'), ':h:h')
execute 'set runtimepath^=' . fnameescape(s:root)
let g:riv_projects = [{'path': s:root, 'name': 'bench'}]
runtime plugin/riv.vim
let s:dir = empty($RIV_BENCH_DIR) ? '/tmp/riv_bench_baseline' : $RIV_BENCH_DIR
let s:mode = empty($RIV_BENCH_MODE) ? 'baseline' : $RIV_BENCH_MODE
call mkdir(s:dir, 'p')
let s:log = []

fun! s:heading(lines, text, mark, rows)
    let fence = repeat(a:mark, strlen(a:text))
    call extend(a:lines, a:rows == 3 ? [fence, a:text, fence] : [a:text, fence])
endfun

fun! s:fixtures()
    let fixtures = []
    for size in [250, 500, 1000, 2000]
        call add(fixtures, ['flat_' . size,
                    \ [''] + repeat(['Heading', '=======', '', 'Body text.', ''], size), size])
    endfor
    let nested = ['']
    let levels = [1, 2, 3, 4, 2, 4, 3, 1, 3, 4, 2, 1]
    for i in range(len(levels))
        call s:heading(nested, 'Title ' . i, ['=', '-', '~', '^'][levels[i]-1], i % 2 + 2)
        call extend(nested, ['', 'Body text.', '', '', '   ', ''])
    endfor
    call add(fixtures, ['nested_jumps', nested, len(levels)])
    call add(fixtures, ['empty_sections', ['', 'One', '===', '', 'Two', '===',
                \ '', 'Child', '-----', '', 'Three', '==='], 3])
    call add(fixtures, ['mixed_todo', ['', 'One', '===', '', '- TODO work',
                \ '  - DONE child', '', 'Sub', '---', '', 'Body.', '', '',
                \ 'Two', '===', '', '- DONE finish', ''], 3])
    call add(fixtures, ['eof_body', ['', 'One', '===', '', 'Sub', '---', '', 'last body'], 2])
    call add(fixtures, ['eof_two_row', ['', 'Last', '===='], 0])
    call add(fixtures, ['eof_three_row', ['', '====', 'Last', '===='], 1])
    call add(fixtures, ['eof_truncated', ['', 'One', '===', '', '----', 'unfinished'], 1])
    call add(fixtures, ['body_10000', repeat(['ordinary paragraph text'], 10000), 0])
    call add(fixtures, ['empty', [''], 0])
    return fixtures
endfun

fun! s:snapshot()
    let sections = []
    for m in b:riv_state.sectmatcher
        call add(sections, [m.bgn, m.end, m.level, m.txt, m.parent, m.title_rows, copy(m.child)])
    endfor
    let objects = []
    for m in b:riv_state.matcher
        call add(objects, [m.type, m.bgn, m.end, m.fdl, get(m, 'td_stat', ''),
                    \ get(m, 'td_child', '')])
    endfor
    return {'flist': copy(b:riv_flist), 'sections': sections,
                \ 'objects': objects, 'foldlevel': b:foldlevel}
endfun

try
    if index(['baseline', 'compare'], s:mode) < 0
        throw 'Invalid RIV_BENCH_MODE'
    endif
    call add(s:log, 'mode=' . s:mode . ' repeats=3')
    call add(s:log, 'fixture blank lines sections level median_ms samples_ms')
    for fixture in s:fixtures()
        for blank in [0, 1, 2]
            noautocmd enew!
            setlocal buftype=nofile bufhidden=wipe foldmethod=manual
            call setline(1, fixture[1])
            let g:riv_fold_blank = blank
            let times = []
            let snapshot = {}
            for trial in range(3)
                unlet! b:riv_flist
                let started = reltime()
                silent call riv#fold#init()
                call add(times, reltimefloat(reltime(started)) * 1000)
                let current = s:snapshot()
                call assert_equal(fixture[2], len(current.sections), fixture[0] . ' section count')
                call assert_equal(line('$')+1, len(current.flist), fixture[0] . ' fold length')
                call assert_equal([''] + getline(1, '$') + [''], b:lines, fixture[0] . ' sentinels')
                if trial == 0
                    let snapshot = current
                else
                    call assert_equal(snapshot, current, fixture[0] . ' repeat')
                endif
            endfor
            let path = s:dir . '/' . fixture[0] . '_blank' . blank . '.json'
            if s:mode == 'baseline'
                if filereadable(path)
                    throw 'Refusing to overwrite baseline: ' . path
                endif
                call writefile([json_encode(snapshot)], path)
            else
                let baseline = json_decode(join(readfile(path), "\n"))
                for field in ['flist', 'sections', 'objects', 'foldlevel']
                    call assert_equal(baseline[field], snapshot[field], path . ' ' . field)
                endfor
                call writefile([json_encode(snapshot)], substitute(path, '\.json$', '.after.json', ''))
            endif
            let median = sort(copy(times), 'f')[1]
            call add(s:log, printf('%s %d %d %d %d %.3f %s', fixture[0], blank,
                        \ line('$'), len(snapshot.sections), snapshot.foldlevel, median,
                        \ join(map(copy(times), 'printf("%.3f", v:val)'), ',')))
        endfor
    endfor
    if !empty(v:errors)
        call extend(s:log, v:errors)
        throw 'Benchmark assertions failed'
    endif
    call add(s:log, 'PASS: all fixtures, repeats, and snapshot checks')
    call writefile(s:log, s:dir . '/' . s:mode . '.txt')
catch
    call extend(s:log, [v:exception, v:throwpoint] + v:errors)
    call writefile(s:log, s:dir . '/' . s:mode . '.txt')
    cquit
endtry
noautocmd qa!
