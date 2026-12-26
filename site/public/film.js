const player=document.getElementById('announcement')
const chapters=document.querySelector('.chapters')
const buttons=[...chapters.querySelectorAll('button')]

function mark(){
  const current=buttons.filter(btn=>Number(btn.dataset.time)<=player.currentTime).at(-1)
  for(const btn of buttons){
    if(btn===current)btn.setAttribute('aria-current','time')
    else btn.removeAttribute('aria-current')
  }
}

if(player.canPlayType('video/mp4; codecs="avc1.64002A, mp4a.40.2"')){
  for(const btn of buttons){
    btn.addEventListener('click',()=>{
      player.currentTime=Number(btn.dataset.time)
      player.play().catch(()=>player.focus())
    })
  }
  player.addEventListener('timeupdate',mark)
  player.addEventListener('seeked',mark)
  player.addEventListener('error',()=>{chapters.hidden=true})
  mark()
  chapters.hidden=false
}
