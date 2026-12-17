// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get cancel => 'Annuler';

  @override
  String get add => 'Ajouter';

  @override
  String get save => 'Enregistrer';

  @override
  String get delete => 'Supprimer';

  @override
  String get retry => 'Réessayer';

  @override
  String get nameLabel => 'Nom';

  @override
  String deleteNamedTitle(String name) {
    return 'Supprimer « $name » ?';
  }

  @override
  String get connectTitle => 'Connectez-vous à votre serveur Imprimur';

  @override
  String get backendUrlLabel => 'URL du serveur';

  @override
  String get passphraseLabel => 'Phrase secrète';

  @override
  String get connectButton => 'Se connecter';

  @override
  String get connectMissingFields =>
      'Entrez l\'URL du serveur et la phrase secrète.';

  @override
  String get connectFailed =>
      'Impossible de joindre un serveur Imprimur à cette URL avec cette phrase secrète.';

  @override
  String get settingsTooltip => 'Paramètres';

  @override
  String get newSet => 'Nouvelle composition';

  @override
  String get newSetSubtitle => 'Un groupe de cadres sur un même mur';

  @override
  String get newFrame => 'Nouveau cadre';

  @override
  String get homeEmpty =>
      'Aucune composition pour l\'instant. Touchez + pour en créer une pour l\'un de vos murs.';

  @override
  String get setsHeading => 'Compositions';

  @override
  String get noSetsYet =>
      'Aucune composition pour l\'instant. Touchez + pour en créer une.';

  @override
  String get framesWithoutSet => 'Cadres hors composition';

  @override
  String frameCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cadres',
      one: '$count cadre',
    );
    return '$_temp0';
  }

  @override
  String get replacePhoto => 'Remplacer la photo';

  @override
  String get choosePhoto => 'Choisir une photo';

  @override
  String get removePhoto => 'Retirer la photo';

  @override
  String get editFrame => 'Modifier le cadre';

  @override
  String get cropPhoto => 'Recadrer la photo';

  @override
  String get cropHint =>
      'Faites glisser pour choisir ce qui apparaît dans l\'ouverture. Pincez ou utilisez le curseur pour zoomer.';

  @override
  String get cropZoom => 'Zoom';

  @override
  String get cropReset => 'Réinitialiser';

  @override
  String printResolutionGood(int ppi, String size) {
    return '$ppi pixels par pouce imprimée en $size : nette.';
  }

  @override
  String printResolutionLow(int ppi, String size) {
    return 'Seulement $ppi pixels par pouce imprimée en $size : elle risque d\'être floue. Dézoomez, ou choisissez une photo plus grande.';
  }

  @override
  String get couldNotOpenPhotos => 'Impossible d\'ouvrir vos photos.';

  @override
  String get uploadingPhoto => 'Envoi de la photo…';

  @override
  String removePhotoTitle(String name) {
    return 'Retirer la photo de « $name » ?';
  }

  @override
  String get removePhotoMessage =>
      'La photo passe dans l\'historique du cadre, d\'où vous pouvez la remettre. La copie dans votre galerie est conservée.';

  @override
  String get remove => 'Retirer';

  @override
  String get deleteFrameMessage =>
      'Le cadre et l\'historique de ses photos sont supprimés définitivement.';

  @override
  String get addExistingFrame => 'Ou ajoutez un cadre hors composition :';

  @override
  String get renameSet => 'Renommer la composition';

  @override
  String get deleteSet => 'Supprimer la composition';

  @override
  String get deleteSetMessage => 'Ses cadres sont conservés, hors composition.';

  @override
  String get addFrameTooltip => 'Ajouter un cadre';

  @override
  String get setEmpty =>
      'Aucun cadre dans cette composition pour l\'instant. Touchez + pour en ajouter un.';

  @override
  String get setHint =>
      'Glissez un cadre pour le placer, touchez-le pour sa photo.';

  @override
  String get enterName => 'Entrez un nom';

  @override
  String get outerSize =>
      'Format du cadre (le tirage qu\'il reçoit, ex. 8 × 10)';

  @override
  String get inches => 'Pouces';

  @override
  String get centimeters => 'Centimètres';

  @override
  String get widthLabel => 'Largeur';

  @override
  String get heightLabel => 'Hauteur';

  @override
  String get setLabel => 'Composition';

  @override
  String get photoColorLabel => 'Photo';

  @override
  String photoColorAsSet(String style) {
    return 'Comme sa composition ($style)';
  }

  @override
  String photoColorDefault(String style) {
    return 'Par défaut ($style)';
  }

  @override
  String get photoColor => 'Couleur';

  @override
  String get photoBlackAndWhite => 'Noir et blanc';

  @override
  String get photoColorLower => 'couleur';

  @override
  String get photoBlackAndWhiteLower => 'noir et blanc';

  @override
  String get noSet => 'Aucune composition';

  @override
  String get enterSize => 'Entrez une taille';

  @override
  String atMostSize(String number, String unit) {
    return '$number $unit au maximum';
  }

  @override
  String get unitInchShort => 'po';

  @override
  String get unitCmShort => 'cm';

  @override
  String get decimalSeparator => ',';

  @override
  String frameSize(String width, String height, String unit) {
    return '$width × $height $unit';
  }

  @override
  String get sizeSeparator => '×';

  @override
  String get photoOpening => 'Ouverture pour la photo (facultatif)';

  @override
  String get photoOpeningHint =>
      'La fenêtre par laquelle on voit la photo, à l\'intérieur du passe-partout s\'il y en a un. Laissez vide si vous ne la connaissez pas encore.';

  @override
  String get openingBothSides => 'Entrez les deux côtés, ou aucun';

  @override
  String get openingTooLarge => 'Plus grande que le cadre';

  @override
  String sizeWithOpening(String size, String opening) {
    return '$size · ouverture $opening';
  }

  @override
  String get settingsTitle => 'Paramètres';

  @override
  String get backendHeading => 'Serveur';

  @override
  String get notConnected => 'Non connecté';

  @override
  String get backendSubtitle =>
      'Les cadres, compositions et photos sont stockés ici.';

  @override
  String get disconnect => 'Se déconnecter';

  @override
  String get disconnectTitle => 'Se déconnecter du serveur ?';

  @override
  String get disconnectMessage =>
      'Vous devrez saisir à nouveau l\'URL et la phrase secrète pour vous reconnecter.';

  @override
  String get disconnectFailed =>
      'Déconnexion impossible : le stockage sécurisé de l\'appareil a échoué. Réessayez.';

  @override
  String get languageHeading => 'Langue';

  @override
  String get languageDevice => 'Langue de l\'appareil';

  @override
  String get languageNameEn => 'English';

  @override
  String get languageNameFr => 'Français';

  @override
  String get languageSaveFailed =>
      'La langue n\'a pas pu être enregistrée sur cet appareil : elle reviendra au prochain lancement.';

  @override
  String get aboutHeading => 'À propos';

  @override
  String get versionLoading => 'Version…';

  @override
  String version(String version) {
    return 'Version $version';
  }

  @override
  String get versionUnknown => 'inconnue';

  @override
  String get checkForUpdates => 'Rechercher des mises à jour';

  @override
  String get upToDate => 'L\'application est à jour.';

  @override
  String get updateCheckFailed => 'Impossible de rechercher des mises à jour.';

  @override
  String get updateUnreachable =>
      'Impossible de rechercher des mises à jour : GitHub est injoignable. Vérifiez votre connexion.';

  @override
  String updateHttpError(int status) {
    return 'Impossible de rechercher des mises à jour : GitHub a répondu par une erreur (HTTP $status).';
  }

  @override
  String get updateUnreadable =>
      'Impossible de rechercher des mises à jour : la réponse de GitHub est illisible.';

  @override
  String updateNotReady(String version) {
    return 'La version $version est sortie mais n\'est pas encore téléchargeable. Réessayez dans quelques minutes.';
  }

  @override
  String get updateAlreadyInProgress => 'Une mise à jour est déjà en cours.';

  @override
  String get updateAvailable => 'Mise à jour disponible';

  @override
  String updateAvailableMessage(String version) {
    return 'La version $version est disponible. Mettre à jour maintenant ?';
  }

  @override
  String get later => 'Plus tard';

  @override
  String get updateNow => 'Mettre à jour';

  @override
  String get installPermissionMessage =>
      'Pour installer cette mise à jour, l\'autorisation d\'installer des applis inconnues est nécessaire. Accordez-la dans les paramètres, puis relancez « Rechercher des mises à jour ».';

  @override
  String get openSettings => 'Ouvrir les paramètres';

  @override
  String get downloadingUpdate => 'Téléchargement de la mise à jour';

  @override
  String get downloadFailed => 'Impossible de télécharger la mise à jour.';

  @override
  String errorWithStatus(String message, int status) {
    return '$message (HTTP $status)';
  }

  @override
  String get errorNetwork => 'Serveur injoignable. Vérifiez votre connexion.';

  @override
  String get errorUnknown => 'Une erreur est survenue.';

  @override
  String get errorLoadFrames => 'Impossible de charger les cadres.';

  @override
  String get errorAddFrame => 'Impossible d\'ajouter le cadre.';

  @override
  String get errorSaveFrame => 'Impossible d\'enregistrer le cadre.';

  @override
  String get errorDeleteFrame => 'Impossible de supprimer le cadre.';

  @override
  String get errorSavePhoto => 'Impossible d\'enregistrer la photo.';

  @override
  String get errorRemovePhoto => 'Impossible de retirer la photo.';

  @override
  String get errorLoadPhoto => 'Impossible de charger la photo.';

  @override
  String get errorSaveCrop => 'Impossible d\'enregistrer le recadrage.';

  @override
  String get errorLoadSets => 'Impossible de charger les compositions.';

  @override
  String get errorAddSet => 'Impossible d\'ajouter la composition.';

  @override
  String get errorRenameSet => 'Impossible de renommer la composition.';

  @override
  String get errorSaveSet => 'Impossible d\'enregistrer la composition.';

  @override
  String get errorDeleteSet => 'Impossible de supprimer la composition.';

  @override
  String get errorUnauthorized =>
      'Le serveur a refusé la phrase secrète. Déconnectez-vous dans les paramètres, puis reconnectez-vous.';

  @override
  String get errorFrameNotFound => 'Ce cadre n\'existe plus.';

  @override
  String get errorSetNotFound => 'Cette composition n\'existe plus.';

  @override
  String get errorNameTooLong => 'Le nom est trop long.';

  @override
  String get errorPhotoEmpty => 'La photo est vide.';

  @override
  String get errorPhotoHeic =>
      'Les photos HEIC ne sont pas encore prises en charge. Choisissez un JPEG, ou réglez votre appareil photo pour enregistrer en JPEG.';

  @override
  String get errorPhotoUnsupported =>
      'La photo doit être une image JPEG, PNG ou WebP.';

  @override
  String errorPhotoTooLarge(int megabytes) {
    return 'La photo ne doit pas dépasser $megabytes Mo.';
  }

  @override
  String get errorPhotoChanged =>
      'La photo du cadre a changé entre-temps. Réessayez.';

  @override
  String get errorPhotoMissing => 'La photo de ce cadre est introuvable.';

  @override
  String get errorOpeningTooLarge =>
      'L\'ouverture pour la photo doit tenir dans le cadre.';

  @override
  String get errorFrameChanged => 'Le cadre a changé entre-temps. Réessayez.';

  @override
  String get printPhotos => 'Imprimer les photos';

  @override
  String get printPhoto => 'Imprimer la photo';

  @override
  String get printPaper => 'Papier';

  @override
  String get paperLetter => 'Lettre';

  @override
  String get paperA4 => 'A4';

  @override
  String get paperPerPhoto => 'Page par photo';

  @override
  String get printHint =>
      'Imprimez à 100 % (« Taille réelle »), pas « Ajuster à la page ». Avant de couper, mesurez une photo entre ses traits de coupe : elle doit faire la taille indiquée dessous. Chaque photo dépasse son ouverture de 3 mm (⅛ po) de chaque côté, pour qu\'aucun bord blanc ne paraisse.';

  @override
  String printCutSize(String size) {
    return 'Imprimée en $size';
  }

  @override
  String printPpiGood(int ppi) {
    return '$ppi pixels par pouce : nette.';
  }

  @override
  String printPpiLow(int ppi) {
    return 'Seulement $ppi pixels par pouce : elle risque d\'être floue.';
  }

  @override
  String printOversized(String paper) {
    return 'Trop grande pour du $paper : imprimée sur une page à part.';
  }

  @override
  String get printNoPhotos =>
      'Aucune photo à imprimer pour l\'instant. Choisissez d\'abord une photo pour un cadre.';

  @override
  String createPdf(int pages) {
    String _temp0 = intl.Intl.pluralLogic(
      pages,
      locale: localeName,
      other: '$pages pages',
      one: '1 page',
    );
    return 'Créer le PDF ($_temp0)';
  }

  @override
  String get creatingPdf => 'Création du PDF…';

  @override
  String get pdfFailed => 'Impossible de créer le PDF.';

  @override
  String printLabel(String name, String size) {
    return '$name · $size';
  }

  @override
  String get printWholeFrame => 'Couper au format du cadre';

  @override
  String get printWholeFrameHint =>
      'Du blanc autour de la photo, pour que le tirage remplisse le cadre derrière le passe-partout, déjà centré.';

  @override
  String printSelectAll(int selected, int total) {
    return 'Toutes les photos ($selected sur $total)';
  }

  @override
  String get photoHistory => 'Historique';

  @override
  String photoHistoryTitle(String name) {
    return 'Historique : $name';
  }

  @override
  String get photoHistoryEmpty =>
      'Aucune photo passée pour l\'instant. Quand vous remplacez ou retirez la photo de ce cadre, elle arrive ici.';

  @override
  String photoHistoryPeriod(String from, String to) {
    return 'Du $from au $to';
  }

  @override
  String get putBackPhoto => 'Remettre';

  @override
  String get photoPutBack =>
      'Photo remise. Celle qu\'elle remplace est dans l\'historique.';

  @override
  String get deleteHistoryPhotoTitle =>
      'Supprimer cette photo définitivement ?';

  @override
  String get deleteHistoryPhotoMessage =>
      'Elle est retirée de l\'historique et ne pourra plus être remise. La copie dans votre galerie est conservée.';

  @override
  String get backToToday => 'Revenir à aujourd\'hui';

  @override
  String get errorLoadHistory =>
      'Impossible de charger l\'historique des photos.';

  @override
  String get errorPutBackPhoto => 'Impossible de remettre la photo.';

  @override
  String get errorDeleteHistoryPhoto =>
      'Impossible de supprimer la photo de l\'historique.';

  @override
  String get errorHistoryNotFound =>
      'Cette photo n\'est plus dans l\'historique.';

  @override
  String get setHistory => 'Historique';

  @override
  String get timelineEmpty =>
      'Aucun changement de photo dans cette composition pour l\'instant.';

  @override
  String get timelineHint =>
      'Glissez d\'un changement de photo à l\'autre. Les cadres sont montrés là où ils sont accrochés maintenant.';

  @override
  String timelineCaption(String date, String changes) {
    return '$date · $changes';
  }

  @override
  String wallChangeAdded(String name) {
    return '$name : nouvelle photo';
  }

  @override
  String wallChangeReplaced(String name) {
    return '$name : photo remplacée';
  }

  @override
  String wallChangeRemoved(String name) {
    return '$name : photo retirée';
  }

  @override
  String semester(String from, String to, String year) {
    return '$from–$to $year';
  }

  @override
  String get printChip => 'Imprimer';

  @override
  String get blackAndWhiteChip => 'N&B';

  @override
  String get editSetTooltip => 'Renommer ou supprimer la composition';

  @override
  String get blackAndWhitePhotos => 'Photos en noir et blanc';
}
