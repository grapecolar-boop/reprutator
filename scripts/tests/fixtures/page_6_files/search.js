$('.nav-search').click(function () {
  $('.sb-search-input').addClass('active');
  $('.nav-search-btn').addClass('active');
});

document.onclick = function(e){
  let search = $('.sb-search-form');

  if ( !search.is(e.target) // если клик был не по нашему блоку
      && search.has(e.target).length === 0 ) { // и не по его дочерним элементам
    if ($(".sb-search-input").hasClass("active")) {
      $('.sb-search-input').removeClass('active');
      $('.nav-search-btn').removeClass('active');
    }
  }
};