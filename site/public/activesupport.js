// Keep the poster legible on small screens. The native controls take
// over as soon as playback begins, and work on their own without JS.
const play=document.getElementById('play-cut')
const video=document.querySelector('video')
if (video.canPlayType('video/mp4')) {
  play.hidden=false
  video.controls=false
  play.addEventListener('click',()=>{
    play.hidden=true
    video.controls=true
    video.play().catch(()=>video.focus())
  })
}
const copy=document.getElementById('copy-cut')
if(navigator.clipboard){
  const url=document.querySelector('[rel=canonical]').href
  copy.hidden=false
  copy.addEventListener('click',async()=>{
    try {
      await navigator.clipboard.writeText(url)
      copy.textContent='Copied'
      setTimeout(()=>{copy.textContent='Copy link'},2100)
    } catch {
      const link=document.createElement('a')
      link.href=url
      link.textContent='Share link ↗'
      link.className=copy.className
      copy.replaceWith(link)
    }
  })
}
