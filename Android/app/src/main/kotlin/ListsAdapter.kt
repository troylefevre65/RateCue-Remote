// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.BaseAdapter
import android.widget.TextView
import org.ratecue.remote.core.LibraryList

/**
 * The lists the library on the Mac can be looked through by, as lines to tap: artists, albums,
 * songs, genres and composers. The library screen shows them while nothing is searched for.
 */
class ListsAdapter(private val context: Context) : BaseAdapter() {
    override fun getCount(): Int = LISTS.size

    override fun getItem(position: Int): LibraryList = LISTS[position]

    override fun getItemId(position: Int): Long = position.toLong()

    override fun getView(position: Int, convertView: View?, parent: ViewGroup): View {
        val view = convertView ?: LayoutInflater.from(context).inflate(R.layout.row_entry, parent, false)
        view.findViewById<TextView>(R.id.row_title).setText(name(LISTS[position]))
        view.findViewById<View>(R.id.row_under).visibility = View.GONE
        view.findViewById<View>(R.id.row_opens).visibility = View.VISIBLE
        return view
    }

    companion object {
        /** In the order they are offered. */
        private val LISTS = listOf(LibraryList.Artists, LibraryList.Albums, LibraryList.Songs, LibraryList.Genres, LibraryList.Composers)

        /** What a list is called on the screen. */
        fun name(list: LibraryList): Int = when (list) {
            LibraryList.Artists -> R.string.list_artists
            LibraryList.Albums -> R.string.list_albums
            LibraryList.Songs -> R.string.list_songs
            LibraryList.Genres -> R.string.list_genres
            LibraryList.Composers -> R.string.list_composers
        }
    }
}
