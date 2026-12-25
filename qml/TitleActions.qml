import QtQuick

// The menus for a title, an episode and a file (hold A, ☰, a long press or
// More… on a title page), and what their choices do. One instance, in Main.
Item {   // (an Item only to hold the Connections below)
    id: actions

    // Everything you can do with a title, from anywhere a poster is shown
    // (hold A, ☰ on a tile, a long mouse/touch press, or More… on its page). From Home's featured row it can also leave the row.
    function titleMenu(card, fromDetails, fromFeatured) {
        // Often after a long press: its menu still answers it.
        sounds.input()
        if (!card || card.type === "more") return
        if (card.version) { actions.versionMenu(card); return }   // hidden on its own (Hidden titles)
        const type = card.type === "movie" ? "movie" : "show"
        const id = card.type === "episode" ? card.showId : card.id
        const d = library.details(type, id)
        if (d.id === undefined) return
        if (fromDetails) {
            // The title page's ⋯ button: only what the page has no button for
            // (play, watched, favorite and Identify are there already), and
            // the More… items directly, not one menu deeper.
            const rest = [{ text: qsTr("Change artwork…"), action: function() { app.openArtwork(type, id, d.title) } }]
            app.confirm(d.title, d.subtitle || "", rest.concat(actions.moreItems(type, id, d)), null, { plain: true })
            return
        }
        const playId = card.type === "episode" ? card.id : d.playId
        let pos = playId > 0 ? (library.playInfo(playId).position || 0) : 0
        const label = card.type === "episode" ? card.code : (type === "show" ? d.playLabel : "")
        let list = []
        if (playId > 0) {
            if (pos > 30) {
                list.push({ text: label ? qsTr("Resume %1").arg(label) : qsTr("Resume %1").arg(Theme.formatTime(pos)),
                            action: function() { app.startPlayer(playId, pos) } })
                list.push({ text: qsTr("Start over"), action: function() { app.startPlayer(playId, 0) } })
            } else {
                list.push({ text: label ? qsTr("Play %1").arg(label) : qsTr("Play"), action: function() { app.startPlayer(playId, 0) } })
            }
        }
        list.push({ text: d.watched ? qsTr("Mark unwatched") : qsTr("Mark watched"),
                    action: function() { library.setWatched(type, id, !d.watched) } })
        list.push({ text: d.favorite ? qsTr("Remove from favorites") : qsTr("Add to favorites"),
                    action: function() { library.toggleFavorite(type, id) } })
        if (fromFeatured)
            list.push({ text: qsTr("Remove from featured"), action: function() {
                library.removeFromFeatured(type, id)
                app.toast(qsTr("“%1” removed from featured. Playing it brings it back.").arg(d.title))
            } })
        // Also unmatched: the user's own file, the folder's picture or None.
        list.push({ text: qsTr("Change artwork…"), action: function() { app.openArtwork(type, id, d.title) } })
        if (!d.matched)
            list.push({ text: qsTr("Identify…"), action: function() { app.openIdentify(type, id, d.title, d.year) } })
        list.push({ text: qsTr("More…"), action: function() { actions.moreMenu(type, id, d) } })
        // Without Play the first row is no main action, so none is lit.
        app.confirm(d.title, d.subtitle || "", list, null, { plain: !(playId > 0) })
    }
    // One episode: play/resume, watched, favorite (its own, shown in the
    // show's Favorites tab). Hold A / ☰ on an episode, or a long press.
    function episodeMenu(ep) {
        // Often after a long press: its menu still answers it.
        sounds.input()
        if (!ep || ep.id === undefined) return
        let pos = library.playInfo(ep.id).position || 0
        let list = []
        if (pos > 30) {
            list.push({ text: qsTr("Resume %1").arg(Theme.formatTime(pos)), action: function() { app.startPlayer(ep.id, pos) } })
            list.push({ text: qsTr("Start over"), action: function() { app.startPlayer(ep.id, 0) } })
        } else {
            list.push({ text: qsTr("Play"), action: function() { app.startPlayer(ep.id, 0) } })
        }
        list.push({ text: ep.watched ? qsTr("Mark unwatched") : qsTr("Mark watched"),
                    action: function() { library.setWatched("episode", ep.id, !ep.watched) } })
        list.push({ text: qsTr("File info…"), action: function() { actions.showFileInfo(ep.id) } })
        // Its still (a film's part shows a frame of the film, nothing to pick).
        if (ep.type !== "part")
            list.push({ text: qsTr("Change artwork…"), action: function() {
                app.openArtwork("still", ep.id, (ep.code || "") + (ep.episodeTitle ? " · " + ep.episodeTitle : "")) } })
        // (A film's part is no episode: the film itself is the favourite.)
        if (ep.type !== "part")
            list.push({ text: ep.episodeFavorite ? qsTr("Remove from favorites") : qsTr("Add to favorites"),
                        action: function() {
                            library.toggleEpisodeFavorite(ep.id)
                            app.toast(ep.episodeFavorite ? qsTr("Removed from favorites") : qsTr("Added to favorites"))
                        } })
        app.confirm((ep.code || "") + (ep.episodeTitle ? " · " + ep.episodeTitle : ""), ep.title || "", list)
    }

    // One file of a movie in several versions: from its tile, or its cover in Hidden titles.
    function versionMenu(v) {
        sounds.input()
        const pos = library.playInfo(v.id).position || 0
        let list = []
        if (pos > 30) {
            list.push({ text: qsTr("Resume %1").arg(Theme.formatTime(pos)), action: function() { app.startPlayer(v.id, pos) } })
            list.push({ text: qsTr("Start over"), action: function() { app.startPlayer(v.id, 0) } })
        } else {
            list.push({ text: qsTr("Play"), action: function() { app.startPlayer(v.id, 0) } })
        }
        list.push({ text: qsTr("File info…"), action: function() { actions.showFileInfo(v.id) } })
        list.push({ text: qsTr("Identify…"), action: function() { app.openIdentify("version", v.id, v.title, 0) } })
        list.push({ text: v.hidden ? qsTr("Unhide this version") : qsTr("Hide this version"), action: function() {
            library.setHidden("version", v.id, !v.hidden)
            app.toast(v.hidden ? qsTr("The %1 version is back").arg(v.code)
                               : qsTr("The %1 version is hidden. Find it in Settings, Hidden titles.").arg(v.code))
        } })
        list.push({ text: qsTr("Remove this version…"), danger: true, action: function() { actions.removeVersionMenu(v) } })
        app.confirm(v.code, v.title || "", list)
    }

    // A season of a show: hold A or ☰ on its tab, or a long press. (The Favorites tab is no season.)
    function seasonMenu(showId, showTitle, season) {
        sounds.input()
        if (!season || season.season < 0) return
        app.confirm(season.title, showTitle, [
            { text: season.watched ? qsTr("Mark season unwatched") : qsTr("Mark season watched"),
              action: function() { library.setSeasonWatched(showId, season.season, !season.watched) } },
            { text: qsTr("Cancel"), action: null } ])
    }

    // File info: the dialog opens at once with a spinner; the probe reads the file in the background and fills it in
    // when it answers (only for the file asked for last, and only if the dialog is still waiting).
    property int fileInfoId: 0
    function fileTitle(itemId) {
        const p = library.playInfo(itemId)
        return p.kind === "episode" ? (p.code + " · " + p.episodeTitle) : (p.title || "")
    }
    function showFileInfo(itemId) {
        fileInfoId = itemId
        app.openFileInfoLoading(actions.fileTitle(itemId))
        library.requestFileInfo(itemId)
    }
    Connections {
        target: library
        function onFileInfoReady(itemId, info) {
            if (itemId !== actions.fileInfoId) return
            actions.fileInfoId = 0
            app.openFileInfo(actions.fileTitle(itemId), info)
        }
    }

    // Less frequent actions, behind More… in the title menu (and listed
    // directly in the title page's ⋯ menu).
    function moreMenu(type, id, d) { app.confirm(d.title, d.subtitle || "", actions.moreItems(type, id, d), null, { plain: true }) }
    function moreItems(type, id, d) {
        let list = []
        if (d.matched)
            list.push({ text: qsTr("Identify…"), action: function() { app.openIdentify(type, id, d.title, d.year) } })
        if (d.matched && library.tmdbKeyStatus === "valid")
            list.push({ text: qsTr("Refresh info"), action: function() {
                library.refreshTitle(type, id)
                app.toast(qsTr("Updating “%1”…").arg(d.title))
            } })
        // A show's file: the episode Play would start; of a movie in several versions, that version.
        const fileId = type === "movie" && !d.versions ? id : (d.playId || 0)
        if (fileId > 0)
            list.push({ text: qsTr("File info…"), action: function() { actions.showFileInfo(fileId) } })
        list.push({ text: qsTr("Move to category…"), action: function() { actions.categoryMenu(type, id, d.title, d.category || "") } })
        list.push({ text: d.hidden ? qsTr("Unhide") : qsTr("Hide"), action: function() {
            library.setHidden(type, id, !d.hidden)
            app.toast(d.hidden ? qsTr("“%1” is back in your library").arg(d.title)
                           : qsTr("“%1” hidden. Find it in Settings, Hidden titles.").arg(d.title))
        } })
        list.push({ text: qsTr("Remove from library…"), danger: true, action: function() { actions.removeMenu(type, id, d.title) } })
        return list
    }
    // Remove a title for good: out of the library (files kept, never re-added),
    // or with its files deleted from disk, a second prompt that is confirmed by holding A.
    function removeMenu(type, id, title) {
        const info = library.removalInfo(type, id)
        const versions = info.choices || []
        let list = [{ text: qsTr("Remove"), action: function() {
            library.removeTitle(type, id, false)
            sounds.play("remove")
            app.toast(qsTr("“%1” removed from your library").arg(title))
            app.leaveTitlePage()   // don't stay on the page of a title that no longer exists
        } }]
        // (No files: they are on a drive that isn't connected.)
        if (info.files > 0)
            list.push({ text: versions.length > 1 ? qsTr("Delete files…") : info.files === 1 ? qsTr("Delete the file…") : qsTr("Delete the files…"), danger: true, action: function() {
                if (versions.length > 1) actions.whichVersionMenu(id, title, versions, info)
                else actions.deleteMenu(type, id, title)
            } })
        list.push({ text: qsTr("Cancel"), action: null })
        app.confirm(qsTr("Remove “%1”?").arg(title),
                    info.versions > 1 ? qsTr("All %1 versions leave your library and won't come back on their own. Your files stay on the drives. To bring them back, go to Settings, then Removed titles.").arg(info.versions)
                                      : qsTr("It leaves your library and won't come back on its own. Your files stay on the drive. To bring it back, go to Settings, then Removed titles."), list)
    }
    // Deleting the files of a movie in several versions: one of them, or all.
    function whichVersionMenu(id, title, versions, info) {
        app.confirm(qsTr("Delete which version?"), title, versions.map(function(v) {
            return { text: Theme.versionChoice(v), action: function() { actions.deleteMenu("version", v.id, v.code) } }
        }).concat([
            { text: qsTr("All %1 versions · %2").arg(info.versions).arg(Theme.formatSize(info.bytes)), danger: true, action: function() { actions.deleteMenu("movie", id, title) } },
            { text: qsTr("Cancel"), action: null },
        ]), null, { plain: true })
    }
    // Out of the library, or deleted: only this version. The page stays, on the others.
    function removeVersionMenu(v) {
        app.confirm(qsTr("Remove the %1 version?").arg(v.code),
                    qsTr("The other versions stay. The file stays on the drive too, unless you delete it. To bring it back, go to Settings, then Removed titles."), [
            { text: qsTr("Remove"), action: function() {
                library.removeTitle("version", v.id, false)
                sounds.play("remove")
                app.toast(qsTr("The %1 version was removed from your library").arg(v.code))
            } },
            { text: library.removalInfo("version", v.id).files === 1 ? qsTr("Delete the file…") : qsTr("Delete the files…"), danger: true,
              action: function() { actions.deleteMenu("version", v.id, v.code) } },
            { text: qsTr("Cancel"), action: null },
        ])
    }
    // name: the title's, or the version's ("4K HDR").
    function deleteMenu(type, id, name) {
        const one = type === "version"
        const info = library.removalInfo(type, id)
        if (info.linked) {
            app.confirm(qsTr("The %1 version can't be deleted alone").arg(name),
                        qsTr("Another version is the same file, found through a link in another folder. Deleting one would delete both. You can hide or remove this one, or delete all versions."),
                        [{ text: qsTr("Close"), action: null }])
            return
        }
        let message = info.files === 1 ? qsTr("Deletes 1 file (%1) for good.").arg(Theme.formatSize(info.bytes))
                                       : qsTr("Deletes %1 files (%2) for good.").arg(info.files).arg(Theme.formatSize(info.bytes))
        if (one) message += " " + qsTr("The other versions stay.")
        if (info.away > 0)
            message += "\n" + (info.away === 1 ? qsTr("1 version is on a drive that isn't connected. It stays.")
                                               : qsTr("%1 versions are on drives that aren't connected. They stay.").arg(info.away))
        app.confirm(one ? qsTr("Delete the %1 version for good?").arg(name) : qsTr("Delete “%1” for good?").arg(name),
                    message + "\n" + qsTr("You can't undo this."), [
            { text: qsTr("Cancel"), action: null },
            { text: qsTr("Hold to delete"), danger: true, hold: true, holdTime: 1500, action: function() {
                if (library.removeTitle(type, id, true, info.paths)) {
                    sounds.play("remove")
                    app.toast(one ? qsTr("The %1 version was deleted").arg(name) : qsTr("“%1” deleted").arg(name))
                    if (!one) app.leaveTitlePage()
                } else {
                    app.toast(qsTr("Couldn't delete some files of “%1”. The drive may be locked. Check it and try again.").arg(name))
                }
            } },
        ], null, { plain: true, detailFirst: true, detail: info.paths.join("\n") })
    }
    function categoryMenu(type, id, title, current) {
        const cats = [{ k: "", t: qsTr("Automatic") }].concat(Theme.categories)
        app.confirm(qsTr("Move “%1” to which category?").arg(title), "", cats.map(function(c) {
            return { text: (c.k === current ? "✓  " : "") + c.t, action: function() {
                // A show moved to Movies is probably a film in parts, or a
                // movie misread as a show: offer to make it movies for real.
                if (type === "show" && c.k === "movies") actions.showToMoviesMenu(id, title)
                else if (type === "movie" && c.k === "shows") actions.movieToShowMenu(id, title)
                else library.setCategory(type, id, c.k)
            } }
        }))
    }
    function showToMoviesMenu(id, title) {
        app.confirm(qsTr("Turn “%1” into movies?").arg(title),
                    qsTr("Each file becomes its own movie. Your watched marks stay. It won't turn back into a series."), [
            { text: qsTr("Turn into movies"), action: function() {
                const n = library.convertToMovies(id, 0).length
                if (n === 0) return   // not saved: the library error says why
                app.toast(n === 1 ? qsTr("“%1” is now a movie").arg(title) : qsTr("“%1” is now %2 movies").arg(title).arg(n))
                app.backPast("show", id)
            } },
            { text: qsTr("Keep as a movie"), action: function() { library.setCategory("show", id, "movies") } },
            { text: qsTr("Cancel"), action: null } ])
    }

    function movieToShowMenu(id, title) {
        app.confirm(qsTr("Turn “%1” into a series?").arg(title),
                    qsTr("It and the other videos in its folder become episodes of one series. Your watched marks stay. They won't turn back into movies."), [
            { text: qsTr("Turn into a series"), action: function() {
                const showId = library.convertToShow(id, 0)
                if (showId <= 0) return
                app.toast(qsTr("“%1” is now a series").arg(title))
                app.backPast("movie", id)
                app.openDetails("show", showId)
            } },
            { text: qsTr("Keep as a series"), action: function() { library.setCategory("movie", id, "shows") } },
            { text: qsTr("Cancel"), action: null } ])
    }
}
