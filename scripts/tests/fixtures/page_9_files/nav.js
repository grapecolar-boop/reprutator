$('.nav-menu-submenu-ico').click(function () {
  $(this).toggleClass('active');
  $(this).next('.nav-menu-submenu').slideToggle();
});

$('.mav-mob-btn').click(function () {
  $('.nav-bg').fadeIn();
  $('.nav-menu').addClass('active');
});

$('.nav-menu-mob-header-close').click(function () {
  $('.nav-menu').removeClass('active');
  $('.nav-bg').fadeOut();
});

$('.nav-bg').click(function () {
  $('.nav-bg').fadeOut();
  $('.nav-menu').removeClass('active');
});

$(window).on('resize', function() {
  if ($(window).width() > 1260) {
    $('.nav-menu-submenu').removeAttr('style');
    $('.nav-bg').fadeOut();
    $('.nav-menu').removeClass('active');
  }
});