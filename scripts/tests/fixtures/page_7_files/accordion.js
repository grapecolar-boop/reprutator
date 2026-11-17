$('.inner-activity-accordion-header-slide-ico').click(function () {
  $(this).parent().toggleClass('active');
  $(this).toggleClass('active');
  $(this).parent().siblings(".inner-activity-accordion-content").slideToggle();
});

$('.inner-activity-accordion-content-item-sublink-ico').click(function () {
  $(this).toggleClass('active');
  $(this).parent().siblings(".inner-activity-accordion-content-item-sublinks").slideToggle();
});

$('.accordion-header').click(function () {
  $(this).children('.accordion-header-status').toggleClass('active');
  $(this).toggleClass('active');
  $(this).siblings('.accordion-content').slideToggle();
});