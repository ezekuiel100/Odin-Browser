package ui

import "core:testing"
import html "../html"
import dom "../dom"
import js "../js"

@(test)
selector_structural_conjunction_queries :: proc(t: ^testing.T) {
    root := html.parse(`<main><ul id="multi"><li id="a" class="x"></li><i></i><li id="b" class="x y"></li><li id="c" class="y"></li><li id="d" class="x y"></li></ul><ul id="single"><li id="only"></li></ul><section id="types"><i></i><b id="b1"></b><b id="b2"></b><i></i></section></main>`)
    defer dom.free_tree(root)
    scripts := []string{
        `document.querySelectorAll('#multi > li:first-child:last-child').length === 0`,
        `document.querySelectorAll('#multi > li:last-child:first-child').length === 0`,
        `document.querySelector('#single > li:first-child:last-child').id === 'only'`,
        `document.querySelectorAll('#types > b:first-of-type:last-of-type').length === 0`,
        `document.querySelector('#types > b:first-of-type:nth-last-of-type(2)').id === 'b1'`,
        `document.querySelector('#types > b:nth-last-of-type(2):first-of-type').id === 'b1'`,
        `document.querySelectorAll('#types > b:first-of-type:only-of-type').length === 0`,
        `document.querySelectorAll('#types > b:last-of-type:nth-of-type(1)').length === 0`,
        `document.querySelector('#types > b:nth-of-type(2):last-of-type').id === 'b2'`,
        `document.querySelectorAll('#types > b:first-of-type:first-child').length === 0`,
        `document.querySelectorAll('#multi > li:only-child:nth-child(2 of .x)').length === 0`,
        `document.querySelectorAll('#multi > li:nth-child(n+3):nth-child(-n+4)').length === 2`,
        `document.querySelectorAll('#multi > li:nth-child(odd):nth-child(even)').length === 0`,
        `document.querySelector('#multi > li:nth-child(3):nth-child(3)').id === 'b'`,
        `document.querySelector('#multi > li:nth-last-child(2):nth-child(4)').id === 'c'`,
        `document.querySelector('#multi > li:nth-child(2 of .x):nth-child(1 of .y)').id === 'b'`,
        `document.querySelector('#multi > li:nth-child(1 of .y):nth-child(2 of .x)').id === 'b'`,
        `document.querySelectorAll('#multi > li:nth-child(2 of .x):nth-last-child(2 of .y)').length === 0`,
        `document.querySelectorAll('#multi > li:first-child:nth-child(1 of .y)').length === 0`,
        `document.querySelectorAll('#multi > li:nth-child(1 of .y):first-child').length === 0`,
        `document.querySelectorAll('#multi > li:not(:first-child:last-child)').length === 4`,
        `document.querySelectorAll(':is(#multi > li:first-child:last-child, #single > li)').length === 1`,
        `document.querySelectorAll(':where(#multi > li:first-child:last-child, #single > li)').length === 1`,
        `document.querySelector('ul:has(> li:first-child:last-child)').id === 'single'`,
        `document.getElementById('b').matches('li:nth-child(2 of .x):nth-child(1 of .y):nth-of-type(2):nth-last-of-type(3)')`,
        `!document.getElementById('a').matches('li:first-child:last-child')`,
        `document.getElementById('b').closest('li:nth-child(2 of .x):nth-child(1 of .y)').id === 'b'`,
        `document.getElementById('multi').querySelector(':nth-child(2 of :scope > .x):nth-child(1 of :scope > .y)').id === 'b'`,
    }
    for script in scripts {
        result := js.run_with_dom(script, root)
        testing.expectf(t, result == true, "%s: %v", script, result)
    }
}
