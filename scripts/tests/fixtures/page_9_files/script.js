function open_search(search_id){
   if (!search_id || !document.getElementById(search_id)) return; 
   document.getElementById(search_id).style.display = "flex";
   var el = document.getElementById(search_id);
   el.getElementsByClassName('search_edit')[0].focus();
}

function close_search(search_id){
   if (!search_id || !document.getElementById(search_id)) return; 
   document.getElementById(search_id).style.display = "none";
}

function changeRegionContacts(url, tpl, update_block_id, selected_id, update_parent_id)
{
    deleteBlock(update_block_id);
    var requestUrl = url+"?xhr=html"+"&tpl="+tpl;
    var response = sendAjaxRequest(requestUrl);
    var newsItemsElem = document.getElementById(update_block_id);
    newsItemsElem.innerHTML = response;
    var selected_el = document.getElementById(selected_id);
    var parent = document.getElementById(update_parent_id);
    parent.innerHTML = selected_el.innerHTML;
    return;
}

function deleteBlock(items_id)
{
    var newsItemsElem = document.getElementById(items_id);
    if (newsItemsElem !== undefined && newsItemsElem !== null )
    {
        var parentElem = newsItemsElem.parentNode;
        parentElem.removeChild(newsItemsElem);
        var newElem = document.createElement("div");
        newElem.id = items_id;
        parentElem.appendChild(newElem);
        newElem.hidden = false;
    }
}

function sendAjaxRequest(url)
{
    var xhr = new XMLHttpRequest();
    xhr.open('GET', url, false);
    xhr.send();

    if (xhr.status !== 200)
    {
        return "";
    }
    else
    {
         return xhr.responseText; // responseText -- текст ответа.
    }
}

function runSelectedContent(index, value) 
{
    changeRegionContacts(index, "commitet", $(this).next().attr("id"));
}

function open_block(block_id,block_id2){
   if (!block_id || !document.getElementById(block_id)) return;
    if(document.getElementById(block_id).style.display=="block"){
    	document.getElementById(block_id).style.display = 'none';
    }else{
    	document.getElementById(block_id).style.display = 'block';
    }
    if(block_id2!=undefined){
    	if(document.getElementById(block_id2).style.display=="block"){
        	document.getElementById(block_id2).style.display = 'none';
        }else{
        	document.getElementById(block_id2).style.display = 'block';
        }
    }
    var count = 0;
    window.onclick = function(){
        if (!count){
            count = 1;
            return;
        }
        document.getElementById(block_id).style.display = 'none';
        window.onclick = null;
    }
}

/*Ajax для ссылок*/
function get_page(url,res_id, set_height, prefix, scroll_block) {
    if (!document.getElementById(res_id)) return;
    if (!prefix){prefix="";}
    if (!set_height){set_heigth=0;}

  //  if (document.getElementById(res_id).clientHeight>100){
   //     document.getElementById(res_id).style.height = document.getElementById(res_id).clientHeight+"px";
      //  var set_height = 1;
   // }
   if (prefix){
        document.getElementById(res_id).innerHTML = document.getElementById(res_id).innerHTML + "<div class=\"preloader\"></div>";
    }else{
        document.getElementById(res_id).innerHTML = "<div class=\"preloader\"></div>";
    }
        
        
	var xhr = new XMLHttpRequest();
	var end_url = 'xhr=html&r=' + Math.random();
        
	url += url.indexOf('?')==-1 ? "?"+end_url : "&"+end_url;
	xhr.open('GET', url, true);
 
	xhr.onreadystatechange = function() {
        if (xhr.readyState != 4) return;
            document.getElementById(res_id).innerHTML = prefix+xhr.responseText;
            if (set_height){
                document.getElementById(res_id).style.height = "auto";
            }else{
                
//            document.getElementById(res_id).parentNode.scrollIntoView({
//                behavior: 'smooth',
//                block: 'start'
//              });
            }
//            if (scroll_block && document.getElementById(scroll_block)){
//           //     let pptarget = document.getElementById("contacts_block").getBoundingClientRect();
//                let ptarget =document.getElementById(scroll_block).parentNode.getBoundingClientRect();
//                let target =document.getElementById(scroll_block).getBoundingClientRect();
//                let el_top = ptarget.height - (target.top - ptarget.top) - 80;
//                $("#"+scroll_block).css("height", el_top);
//                $("#"+scroll_block).mCustomScrollbar({
//                        theme:"minimal-dark",
//                        alwaysShowScrollbar:2
//                });
//            }
            return false;
	}
	xhr.send(null);
	return false;
}
let region_news = {};
$(document).ready(function () {
    $(".reg_news_top a").on('click', function() {
//      alert("Div clicked!");
//      return false;
//    });
        let url=$(this).attr("href");
        if (!(curr_url in region_news) && document.getElementById("reg_news_content").innerHTML.indexOf("preloader")==-1){
            region_news[curr_url] = document.getElementById("reg_news_content").innerHTML;
        }
        curr_url = url;
        $(".reg_news_top a").removeClass("reg_news_sel");
        $(this).addClass("reg_news_sel");
        if (url in region_news){
            document.getElementById("reg_news_content").innerHTML = region_news[url];
        }else{            
            get_page(url, "reg_news_content",1);
        }
        return false;
    });
    
    $(".phv_title div").on('click', function() {
//      alert("Div clicked!");
//      return false;
//    });
        let block_id=$(this).attr("rel");
        
        $(".phv_title div").removeClass("phv_title_sel");
        $(".phv_content").removeClass("phv_content_sel");
        $(this).addClass("phv_title_sel");
        $("#"+block_id).addClass("phv_content_sel");
        
        return false;
    });
    
    $(".video_pr").on('click', function() {
        $(this).hide();
      //  $("#"+$(this).attr("vrel")+" frame").click();
      //  console.log("id = "+$(this).attr("rel"));
                //   var player = videojs($(this).attr("rel"));
//        var player = videojs($(this).attr("rel"), {
//            techOrder: ['youtube'], // Указывает, что YouTube - первый вариант
//            sources: [{
//              type: 'video/youtube',
//              src: $(this).attr("vrel") // Или URL видео
//            }]
//          });
//        player.play();
    });
    
    $(".svg_obl").on('click', function() {
        show_contacts($(this));
    });

    //$(".svg_obl").on('mouseover', function() {
    //    show_contacts($(this).attr("rel"), $(this).attr("title"));
    //});

    $(".map_gerb").on('click', function() {
        show_contacts($(this));
    });
    
    $(".option").on('click', function() {
        show_b_contacts($(this).attr("rel"), this);
    });
    
//    $('.carusel_in_text a').on('click', function(){
//        return false;
//    });
    
    $('.carusel_in_text a').each(function(){
        $(this).removeAttr("href");
    });
    
    $('.carusel_in_text a').each(function(){
        $(this).removeAttr("href");
    });
    
    $('.carusel_in_text').each(function(){
        
        
    });
    
    $('.big_list').each(function() {
        let b_id = $(this).attr("id");
        let general_id = b_id.replace("big_list_", "");
       // let pr_id = b_id.replace("big_", "preview_");
        let pr_id = "preview_list_"+general_id;
        
        $('#'+b_id).before('<div class="big_carusel" id="big_'+general_id+'"></div>');
        $('#'+b_id).before('<div class="preview_carusel" id="preview_'+general_id+'"></div>');
        $('#'+b_id).appendTo("#big_"+general_id);
        $('#'+pr_id).appendTo("#preview_"+general_id);
        
      //  $('#'+pr_id).before('<div class="middle_c"></div>');
        $('#'+pr_id).before('<div class="prev" id="prev_'+general_id+'"></div>');
        $('#'+pr_id).after('<div class="next" id="next_'+general_id+'"></div>');
        $('#'+b_id).before('<div class="prev_big" id="prev_big_'+general_id+'"></div>');
        $('#'+b_id).after('<div class="next_big" id="next_big_'+general_id+'"></div>');
        $(this).slick({
            dots: false,
            infinite: false,
            autoplay: false,
            slidesToShow: 1,
            slidesToScroll: 1,
            arrows: true,
            lazyLoad: 'ondemand',
            speed: 500,
            asNavFor: '#'+pr_id,
            prevArrow: $("#prev_big_"+general_id),
            nextArrow: $("#next_big_"+general_id),
            fade: true,
            cssEase: 'linear'
        });
        
        $('#'+pr_id).slick({
            dots: false,
            infinite: false,
            autoplay: false,
            slidesToShow: 5,
            slidesToScroll: 1,
            arrows: true,
            lazyLoad: 'ondemand',
            speed: 500,
            prevArrow: $("#prev_"+general_id),
            nextArrow: $("#next_"+general_id),
            asNavFor: '#'+b_id,
            focusOnSelect: true,
            centerMode: false,
            responsive: [
                {
                  breakpoint: 1200,
                  settings: {
                    slidesToShow: 4,
                    slidesToScroll: 1, 
                  }
                },
                {
                  breakpoint: 1000,
                  settings: {
                    slidesToShow: 3,
                    slidesToScroll: 1, 
                  }
                },
                {
                  breakpoint: 800,
                  settings: {
                    slidesToShow: 3,
                    slidesToScroll: 1, 
                  }
                },
                {
                  breakpoint: 600,
                  settings: {
                    slidesToShow: 2,
                    slidesToScroll: 1, 
                  }
                }
                ,
                {
                  breakpoint: 500,
                  settings: {
                    slidesToShow: 1,
                    slidesToScroll: 1, 
                  }
                }
             ]
        });
    });
    
    
    $("#photo_big").slick({
        dots: false,
        infinite: false,
        autoplay: false,
        slidesToShow: 1,
        slidesToScroll: 1,
        arrows: false,
        lazyLoad: 'ondemand',
        speed: 500,
        asNavFor: '#preview_list',
//        prevArrow: $("#prev_big_"+general_id),
//        nextArrow: $("#next_big_"+general_id),
        fade: true,
        cssEase: 'linear'
    });

    $("#preview_list").slick({
        dots: false,
        infinite: false,
        autoplay: false,
        slidesToShow: 5,
        slidesToScroll: 1,
        arrows: true,
        lazyLoad: 'ondemand',
        speed: 500,
        prevArrow: $("#photo_list_prev"),
        nextArrow: $("#photo_list_next"),
        asNavFor: '#photo_big',
        focusOnSelect: true,
        centerMode: false,
        responsive: [
            {
              breakpoint: 1200,
              settings: {
                slidesToShow: 4,
                slidesToScroll: 1, 
              }
            },
            {
              breakpoint: 1000,
              settings: {
                slidesToShow: 3,
                slidesToScroll: 1, 
              }
            },
            {
              breakpoint: 800,
              settings: {
                slidesToShow: 3,
                slidesToScroll: 1, 
              }
            },
            {
              breakpoint: 600,
              settings: {
                slidesToShow: 2,
                slidesToScroll: 1, 
              }
            }
         ]
    });
        
});


function setAction(input_id, el_id, value, el, parent_id){
    if (!input_id || !document.getElementById(input_id) || !el_id || !document.getElementById(el_id) || !el) return false;
    document.getElementById(input_id).value = value;
    document.getElementById(el_id).innerHTML = el.innerHTML;
    if (parent_id){
        document.getElementById(parent_id).style.display = 'none';
    }else{
        el.parentNode.style.display = 'none';
    }
}

function form_submit(form_id){
	var form_el = document.getElementById(form_id);
	//alert(form_el);
	if (form_el.attributes.ajax){
		show_hear(form_el.attributes.action.nodeValue, form_el.attributes.content_id.nodeValue, form_el)
	}else{
		form_el.submit();
	}
}



let contacts = {};

function show_contacts(el){
    let rel = el.attr("rel");
    let title = el.attr("title");
    $(".svg_obl").removeClass("sel_el");
    $(".map_gerb").removeClass("sel_el");
    el.addClass("sel_el");
    if (!(curr_contacts in contacts) && document.getElementById("contacts_info_inner").innerHTML.indexOf("preloader")==-1){
        contacts[curr_contacts] = document.getElementById("contacts_info_inner").innerHTML;
    } 
    curr_contacts = rel;
    if (curr_contacts in contacts){
        document.getElementById("contacts_info_inner").innerHTML = contacts[curr_contacts];
    }else{        
        document.getElementById("contacts_info_inner").innerHTML = "<div class='shape'></div><div class='contacts_info_title'>"+title+"</div>";
        get_page(curr_contacts+"?tpl=commitet", "contacts_info_inner",0,"<div class='shape'></div><div class='contacts_info_title'>"+title+"</div>", "contacts_content");
    }
    return false;
}



let b_contacts = {};

function show_b_contacts(rel, el){
    if (!(curr_bcontacts in b_contacts) && document.getElementById("bottom_left_menu_info").innerHTML.indexOf("preloader")==-1){
        b_contacts[curr_bcontacts] = document.getElementById("bottom_left_menu_info").innerHTML;
    } 
    document.getElementById("dropdown_contacts_region_block_bottom").innerHTML = el.innerHTML;
    curr_bcontacts = rel;
    if (curr_bcontacts in b_contacts){
        document.getElementById("bottom_left_menu_info").innerHTML = b_contacts[curr_bcontacts];
    }else{            
        get_page(curr_bcontacts+"?tpl=commitet", "bottom_left_menu_info");
    }
    return false;
}