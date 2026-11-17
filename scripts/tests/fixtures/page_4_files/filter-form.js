function checkInputs() {
  var allEmpty = true;

  // Перебираем все обязательные поля
  $('.required-field').each(function() {
    if ($(this).val().trim() !== '') {
      allEmpty = false; // Если есть значение, меняем флаг
    }
  });

  // Если все поля пусты, отключаем кнопку, иначе - включаем
  $('#submitBtn').prop('disabled', allEmpty);
}

// Запускаем проверку при вводе текста или изменении полей
$('.required-field').on('keyup input change', checkInputs);