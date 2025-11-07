# client.exs
defmodule GradeClient do
  def start(server_node) when is_atom(server_node) do
    IO.puts("Intentando conectar con #{inspect(server_node)} ...")

    case Node.connect(server_node) do
      true ->
        IO.puts("Conectado a #{inspect(server_node)}. Enviando ping...")
        # le enviamos ping para comprobar que el servidor está vivo
        send({:grade_server, server_node}, {:ping, self()})

        receive do
          {:pong, _node} ->
            IO.puts("Servidor respondió. Solicitando lista de trabajos...")
            pedir_y_mostrar_trabajos(server_node)
        after
          3_000 ->
            IO.puts(
              "No hubo respuesta al ping. Asegúrate de que el servidor esté corriendo y registrado."
            )
        end

      false ->
        IO.puts("No se pudo conectar al nodo #{inspect(server_node)}. Revisa el nombre y cookie.")
    end
  end

  defp pedir_y_mostrar_trabajos(server_node) do
    send({:grade_server, server_node}, {:list_trabajos, self()})

    receive do
      {:trabajos, trabajos} ->
        menu_loop(server_node, trabajos)
    after
      3_000 ->
        IO.puts("No recibimos la lista de trabajos (timeout).")
    end
  end

  # nuevo loop de menú para permitir múltiples consultas
  defp menu_loop(server_node, trabajos) do
    IO.puts("\nLista de trabajos:")

    Enum.with_index(trabajos, 1)
    |> Enum.each(fn {t, idx} ->
      IO.puts("#{idx}. [#{t[:id]}] #{t[:titulo]} (#{t[:fecha]})")
    end)

    IO.puts("""
    Opciones:
     - Elige un trabajo por número
     - Escribe el título exacto
     - 'r' para refrescar la lista
     - 'q' para salir
    """)

    choice = String.trim(IO.gets("> Select: ") || "")

    cond do
      choice == "" ->
        IO.puts("No seleccionaste nada. Volviendo al menú.")
        menu_loop(server_node, trabajos)

      choice in ["q", "Q"] ->
        IO.puts("Saliendo del cliente.")

      choice in ["r", "R"] ->
        # pedir lista otra vez y volver al loop
        send({:grade_server, server_node}, {:list_trabajos, self()})
        receive do
          {:trabajos, new_trabajos} ->
            menu_loop(server_node, new_trabajos)
        after
          3_000 ->
            IO.puts("Timeout al refrescar. Volviendo al menú anterior.")
            menu_loop(server_node, trabajos)
        end

      String.match?(choice, ~r/^\d+$/) ->
        idx = String.to_integer(choice)

        if idx >= 1 and idx <= length(trabajos) do
          trabajo = Enum.at(trabajos, idx - 1)
          solicitar_autores_por_id(server_node, trabajo[:id])
        else
          IO.puts("Índice fuera de rango.")
        end

        IO.gets("Presiona ENTER para volver al menú...")
        menu_loop(server_node, trabajos)

      true ->
        # tratar como título
        solicitar_autores_por_titulo(server_node, choice)
        IO.gets("Presiona ENTER para volver al menú...")
        menu_loop(server_node, trabajos)
    end
  end

  defp solicitar_autores_por_id(server_node, id) do
    send({:grade_server, server_node}, {:autores_por_trabajo_por_id, self(), id})

    receive do
      {:autores, autores} ->
        mostrar_autores(autores)
    after
      3_000 ->
        IO.puts("Timeout esperando autores por id.")
    end

    :ok
  end

  defp solicitar_autores_por_titulo(server_node, titulo) do
    send({:grade_server, server_node}, {:autores_por_trabajo_por_titulo, self(), titulo})

    receive do
      {:autores, autores} ->
        mostrar_autores(autores)
    after
      3_000 ->
        IO.puts("Timeout esperando autores por título.")
    end

    :ok
  end

  defp mostrar_autores({:error, :trabajo_no_encontrado}) do
    IO.puts("Trabajo no encontrado.")
    :ok
  end

  defp mostrar_autores(autores) when is_list(autores) do
    if autores == [] do
      IO.puts("No se encontraron autores para ese trabajo.")
    else
      IO.puts("\nAutores asociados:")

      Enum.each(autores, fn a ->
        IO.puts(" - #{a[:nombre]} #{a[:apellidos]} (Cédula: #{a[:cedula]})")
        IO.puts("   Programa: #{a[:programa]} - Título: #{a[:titulo]}")
      end)
    end

    :ok
  end
end
