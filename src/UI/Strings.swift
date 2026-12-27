import Foundation

extension Studio {
    func flagText(_ f:Flag)->(String,String) {
        let v:(String,String,String,String)
        switch f {
        case .clean:v=("Чистый режим","Оставить в кадре только видео. Коснитесь экрана, чтобы вернуться.","Cinema mode","Tap to bring the controls back.")
        case .autoplay:v=("Автозапуск","Начинать ролик при открытии.","Autoplay","Start the video as it opens.")
        case .autoNext:v=("Автопрокрутка","Следующий файл по таймеру. Пауза останавливает отсчёт.","Auto advance","The timer stops when playback pauses.")
        case .loop:v=("Повтор","Заново проигрывать тот же ролик.","Loop","Restart the current clip when it ends.")
        case .hideLiked:v=("Пропускать любимые","Скрыть отмеченное сердцем из очереди.","Skip liked items","Omit favorites from upcoming items.")
        case .hideSeen:v=("Пропускать просмотренные","Работает с локальной историей.","Skip watched","Use your local viewing history.")
        case .resume:v=("Запоминать позицию","Вернуться к текущему файлу и времени.","Remember position","Resume your last file and time.")
        case .profileChip:v=("Плашка профиля","Дважды коснитесь, чтобы вернуться к предыдущему профилю.","Profile chip","Double-tap to return to the last profile.")
        case .titles:v=("Подписи","Имя файла и автор в нижней части ленты.","Captions","Show the file title and author.")
        case .markSeen:v=("Метка просмотра","Показывать галочку на открытых файлах.","Watched badge","Mark previously opened items.")
        case .haptics:v=("Тактильный отклик","Лёгкая вибрация при выборе.","Haptics","A light tap when you make a choice.")
        case .mascotSound:v=("Звук при касании","Короткий сигнал при поглаживании.","Pet sound","A short chirp when you pet a mascot.")
        case .react:v=("Реакция на лайк","Сердечки при добавлении в любимые.","React to likes","An animation when you tap the heart.")
        case .energy:v=("Пауза при экономии энергии","Останавливает анимацию в режиме энергосбережения.","Low power pause","Stop movement in Low Power Mode.")
        case .pauseIdle:v=("Пауза без касаний","Остановить движение через заданный интервал.","Pause on idle","Pause when you stop interacting.")
        case .showKeyboard:v=("При открытой клавиатуре","Показывать дорожку над клавиатурой.","Show over keyboard","Keep the track above the keyboard.")
        case .keepHistory:v=("История просмотров","Сохраняется на этом устройстве. Отключение очищает историю.","Viewing history","Stored on this device. Turning this off clears history.")
        case .metadata:v=("Сохранять метаданные","Записывать описание и размер рядом с файлом.","Keep metadata","Add a JSON description beside new files.")
        case .reminder:v=("Напоминать о перерыве","Только время в этой ленте.","Break reminder","Only counts time in this app's feed.")
        case .biometrics:v=("Защита профилей","Открывать профили с Face ID, Touch ID или кодом устройства.","Protect profiles","Use Face ID, Touch ID or your device passcode.")
        case .savePhotos:v=("Копировать в Фото","При добавлении изображений или видео понадобится разрешение.","Copy to Photos","Needs permission to add images or videos.")
        case .accentFromPhoto:v=("Цвет из аватарки","Использовать основной оттенок фотографии активного профиля.","Avatar color","Use the dominant color of your active profile image.")
        case .roundFont:v=("Скруглённый шрифт","Отключите для обычной системной гарнитуры.","Rounded font","Turn off to use the standard system font.")
        case .fab:v=("Плавающая кнопка","Перетащите её к удобному краю ленты.","Floating button","Drag it to either edge of the feed.")
        case .logoStamp:v=("Маскот на копии","Добавлять иллюстрацию только к экспортируемой копии. Оригинал сохраняется.","Mascot on export","Decorate exported copies. Originals stay intact.")
        case .safeMode:v=("Безопасный режим","Останавливает анимацию, автозапуск и эффекты экспорта.","Safe mode","Turn off animation, autoplay and export effects.")
        case .gestures:v=("Жесты ленты","Двойной тап ставит лайк, удержание открывает быстрые действия.","Feed gestures","Double-tap to like. Hold for quick actions.")
        }
        return english ? (v.2,v.3):(v.0,v.1)
    }
    func stateName(_ state:JobState)->String{
        switch state{
        case .queued:return t("В очереди","Queued")
        case .running:return t("Загрузка","Downloading")
        case .paused:return t("Пауза","Paused")
        case .done:return t("Готово","Done")
        case .cancelled:return t("Отменено","Cancelled")
        case .failed:return t("Ошибка","Failed")
        }
    }
}
