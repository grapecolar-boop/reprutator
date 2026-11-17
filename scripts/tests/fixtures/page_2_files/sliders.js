$('.section-useful-links-slider').slick({
  slidesToShow: 4,
  slidesToScroll: 2,
  arrows: false,
  dots: true,
  responsive: [
    {
      breakpoint: 1260,
      settings: {
        slidesToShow: 3,
        slidesToScroll: 2
      }
    },
    {
      breakpoint: 900,
      settings: {
        slidesToShow: 2,
        arrows: false
      }
    },
    {
      breakpoint: 600,
      settings: {
        slidesToShow: 1,
        slidesToScroll: 1,
        arrows: false
      }
    },
  ]
});

$('.partners-slider').slick({
  slidesToShow: 6,
  slidesToScroll: 3,
  arrows: true,
  dots: true,
  infinite: false,
  prevArrow: '<button type="button" class="slick-prev"><svg viewBox="0 0 22 39.4" width="22" height="39.4"><use href="/desimages/dev/ico/icons-index_slider-navigation-sprite.svg#slider-prev"></use></svg></button>',
  nextArrow: '<button type="button" class="slick-next"><svg viewBox="0 0 22 39.4" width="22" height="39.4"><use href="/desimages/dev/ico/icons-index_slider-navigation-sprite.svg#slider-next"></use></svg></button>',
  responsive: [
    {
      breakpoint: 1260,
      settings: {
        slidesToShow: 4,
        slidesToScroll: 2
      }
    },
    {
      breakpoint: 900,
      settings: {
        slidesToShow: 2,
        slidesToScroll: 2,
        arrows: true
      }
    },
    {
      breakpoint: 600,
      settings: {
        slidesToShow: 1,
        slidesToScroll: 1,
        arrows: true
      }
    },
  ]
});

$('.section-statistics-slider').slick({
  slidesToShow: 4,
  prevArrow: '<button type="button" class="slick-prev"><svg viewBox="0 0 22 39.4" width="22" height="39.4"><use href="/desimages/dev/ico/icons-index_slider-navigation-sprite.svg#slider-prev"></use></svg></button>',
  nextArrow: '<button type="button" class="slick-next"><svg viewBox="0 0 22 39.4" width="22" height="39.4"><use href="/desimages/dev/ico/icons-index_slider-navigation-sprite.svg#slider-next"></use></svg></button>',
  responsive: [
    {
      breakpoint: 1260,
      settings: {
        slidesToShow: 3
      }
    },
    {
      breakpoint: 900,
      settings: {
        slidesToShow: 2
      }
    },
    {
      breakpoint: 600,
      settings: {
        slidesToShow: 1
      }
    },
  ]
});

$('.inner-section-photo-gallery-main').slick({
  slidesToShow: 1,
  slidesToScroll: 1,
  infinite: false,
  arrows: false,
  fade: false,
  centerMode: false,
  focusOnSelect: true,
  asNavFor: '.inner-section-photo-gallery-nav'
});

$('.inner-section-photo-gallery-nav').slick({
  slidesToShow: 7,
  slidesToScroll: 1,
  prevArrow: '<button type="button" class="slick-prev"><svg viewBox="0 0 22 39.4" width="22" height="39.4"><use href="img/dev/ico/icons-index_slider-navigation-sprite.svg#slider-prev"></use></svg></button>',
  nextArrow: '<button type="button" class="slick-next"><svg viewBox="0 0 22 39.4" width="22" height="39.4"><use href="img/dev/ico/icons-index_slider-navigation-sprite.svg#slider-next"></use></svg></button>',
  infinite: false,
  asNavFor: '.inner-section-photo-gallery-main',
  dots: false,
  centerMode: false,
  focusOnSelect: true,
  responsive: [
    {
      breakpoint: 900,
      settings: {
        slidesToShow: 5
      }
    },
    {
      breakpoint: 600,
      settings: {
        slidesToShow: 2
      }
    }
  ]
});
