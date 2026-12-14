const cover = document.querySelector("#tutorial-cover");

cover?.addEventListener("click", (event) => {
  if (event.defaultPrevented || event.button !== 0 || event.metaKey ||
      event.ctrlKey || event.altKey || event.shiftKey) return;

  const player = document.createElement("iframe");
  player.className = "tutorial-frame";
  player.title = "How to Restore Old Photos on a Mac";
  player.src = cover.dataset.embed;
  player.allow = "autoplay; encrypted-media; picture-in-picture; fullscreen";
  player.allowFullscreen = true;
  player.referrerPolicy = "strict-origin-when-cross-origin";

  event.preventDefault();
  cover.replaceWith(player);
  player.focus();
});
