import {readFileSync} from 'node:fs'
import assert from 'node:assert/strict'
import test from 'node:test'
import vm from 'node:vm'

const unit = readFileSync(new URL('../source/account/official_page.blood', import.meta.url), 'utf8')
const source = unit.split('const OFFICIAL_PAGE:str=r#"')[1].split('"#')[0].trim()
const site = 'https://www.nicovideo.jp'
const host = 'https://public.nvcomment.nicovideo.jp'
const watch = {viewer:{id:12},video:{id:'sm9'},comment:{nvComment:{
  params:{targets:[{id:'105',fork:'main'}]}, server:host, threadKey:'mock-only'
}}}
const page = {threads:[{id:'105',fork:'main',comments:[{body:'sample',vposMs:91}]}]}
function response (data, options={}) {
  const {status=200, headers={}, meta=200}=options
  return new Response(JSON.stringify({meta:{status:meta}, data}), {status,headers})
}
function createPage (replies, location={origin:site,pathname:'/'}) {
  const calls = []
  const window = {}
  window.top=window
  const context = vm.createContext({
    window, location, AbortController, AbortSignal, setTimeout, clearTimeout, TextDecoder, URL,
    crypto:{randomUUID:()=> '12345678-abcd-1234-abcd-123456789012'},
    fetch:async (url, options)=>{
      calls.push({url:String(url), options})
      if (!replies.length) throw new Error('unexpected request')
      const result = replies.shift()
      return typeof result==='function' ? result(options.signal) : result
    }
  })
  const run=vm.runInContext(source, context)
  return {run,calls,window}
}

test('no site, subframe or watch-page input is evaluated', async()=>{
  for (const loc of [{origin:'http://www.nicovideo.jp',pathname:'/'},{origin:site,pathname:'/watch/sm9'}]){
    const {calls,run}=createPage([],loc)
    assert.equal(await run('',0,'q'), 'login')
    assert.equal(calls.length,0)
  }
  const other=createPage([])
  other.window.top={}
  assert.equal(await other.run('',0,'q'),'login')
  assert.equal(other.calls.length,0)
})
test('a login check reports state only and clears its controller', async()=>{
  const {run,calls,window}=createPage([response({id:77, name:'private-test-value'})])
  assert.equal(await run('',0,'q'),'ready')
  assert.equal(calls[0].url,'https://nvapi.nicovideo.jp/v1/users/me')
  assert.equal(calls[0].options.credentials,'include')
  assert.equal(calls[0].options.redirect,'error')
  assert.equal(calls.length,1)
  assert.ok(!('q' in window))
})
test('authenticated page uses a bounded cursor and no credentials on the comment service', async()=>{
  const {run,calls}=createPage([response(watch),response(page)])
  const r=await run('sm9',101,'q')
  assert.equal(calls.length,2)
  assert.ok(calls[0].url.startsWith('/api/watch/v3/sm9?'))
  assert.equal(calls[0].options.credentials,'same-origin')
  assert.equal(calls[1].url,host+'/v1/threads')
  assert.equal(calls[1].options.credentials,'omit')
  assert.deepEqual(JSON.parse(calls[1].options.body).additionals,{when:101})
  assert.equal(JSON.parse(r.page).data.threads[0].comments[0].body,'sample')
  assert.equal(JSON.parse(r.targets)[0].id,'105')
  assert.ok(!JSON.stringify(r).includes('mock-only'))
})
test('errors, partial bodies and ambiguous thread targets are terminal', async()=>{
  for (const [res, reason] of [
    [response(watch,{status:401}),'login'],[response(watch,{meta:429}),'limit'],
    [response(watch,{status:403}),'refused'],[response(watch,{headers:{'Content-Range':'bytes 1-2/4'}}),'invalid'],
    [response(watch,{headers:{'Content-Length':'8388609'}}),'invalid'],
    [response({...watch,video:{id:'sm10'}}),'invalid'],[response({...watch,viewer:{}}),'login']
  ]){
    const {run,calls}=createPage([res])
    assert.equal(await run('sm9',101,'q'),reason)
    assert.equal(calls.length,1)
  }
  for (const value of ['https://www.nicovideo.jp','http://nvcomment.nicovideo.jp',host+'/watch',host+'.invalid']){
    const data=structuredClone(watch)
    data.comment.nvComment.server=value
    const {run,calls}=createPage([response(data)])
    assert.equal(await run('sm9',101,'q'),'invalid')
    assert.equal(calls.length,1)
  }
  const dup=structuredClone(watch)
  dup.comment.nvComment.params.targets.push({fork:'main',id:'105'})
  assert.equal(await createPage([response(dup)]).run('sm9',101,'q'),'invalid')
})
test('the host can cancel a pending request, and the page clears the reference', async()=>{
  const {run,window,calls}=createPage([signal=>new Promise((_,reject)=>{
    signal.addEventListener('abort', ()=>reject(signal.reason), {once:true})
  })])
  const pending=run('sm9',202,'q')
  window.q.abort()
  assert.equal(await pending,'timeout')
  assert.ok(!('q' in window))
  assert.equal(calls.length,1)
})
