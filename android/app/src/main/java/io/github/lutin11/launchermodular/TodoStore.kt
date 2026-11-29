package io.github.lutin11.launchermodular

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

data class Todo(
    val id: String,
    val name: String,
    val done: Boolean,
    val createdAt: Long
)

class TodoStore(context: Context) {

    private val preferences =
        context.getSharedPreferences("launcher_todos", Context.MODE_PRIVATE)

    fun load(): List<Todo> {
        val raw = preferences.getString("todos", null) ?: return emptyList()
        return try {
            val array = JSONArray(raw)
            buildList {
                for (index in 0 until array.length()) {
                    val item = array.getJSONObject(index)
                    add(
                        Todo(
                            id = item.getString("id"),
                            name = item.optString("name"),
                            done = item.optBoolean("done", false),
                            createdAt = item.optLong("createdAt", 0L)
                        )
                    )
                }
            }.sortedWith(compareByDescending<Todo> { it.createdAt }.thenByDescending { it.id })
        } catch (error: Exception) {
            emptyList()
        }
    }

    fun save(todos: List<Todo>) {
        val array = JSONArray()
        todos.forEach { todo ->
            array.put(
                JSONObject()
                    .put("id", todo.id)
                    .put("name", todo.name)
                    .put("done", todo.done)
                    .put("createdAt", todo.createdAt)
            )
        }
        preferences.edit().putString("todos", array.toString()).apply()
    }

    fun create(name: String): Todo =
        Todo(UUID.randomUUID().toString(), name, false, System.currentTimeMillis())
}
