# server.exs
defmodule GradeServer do
  # Arranca el proceso servidor (y lo registra con nombre local :grade_server)
  def start(data_dir \\ "data") do
    {:ok, autores} = load_data(Path.join(data_dir, "autores.exs"))
    {:ok, trabajos} = load_data(Path.join(data_dir, "trabajos.exs"))

    pid =
      spawn(fn ->
        loop(%{autores: autores, trabajos: trabajos})
      end)

    # Registrar para poder direccionarlo como {:grade_server, node}
    Process.register(pid, :grade_server)
    IO.puts("Servidor iniciado y registrado como :grade_server (PID: #{inspect(pid)})")
    {:ok, pid}
  end

  defp load_data(path) do
    if File.exists?(path) do
      {data, _binding} = Code.eval_file(path)
      {:ok, data}
    else
      {:error, :no_file}
    end
  end

  # loop mantiene el estado en memoria
  defp loop(state = %{autores: _autores, trabajos: _trabajos}) do
    receive do
      {:list_trabajos, from_pid} ->
        # enviamos la lista de trabajos (sin descripción larga si quieres)
        send(from_pid, {:trabajos, state.trabajos})
        loop(state)

      {:autores_por_trabajo_por_id, from_pid, trabajo_id} ->
        autores = autores_for_trabajo(state, trabajo_id, :id)
        send(from_pid, {:autores, autores})
        loop(state)

      {:autores_por_trabajo_por_titulo, from_pid, titulo} ->
        autores = autores_for_trabajo(state, titulo, :titulo)
        send(from_pid, {:autores, autores})
        loop(state)

      {:ping, from_pid} ->
        send(from_pid, {:pong, Node.self()})
        loop(state)

      # Mensaje desconocido
      {other, from} ->
        IO.puts("Servidor: mensaje no reconocido #{inspect(other)} desde #{inspect(from)}")
        loop(state)
    end
  end

  defp autores_for_trabajo(%{autores: autores, trabajos: trabajos}, key, :id) do
    trabajos
    |> Enum.filter(fn t -> t.id == key || t[:id] == key end)
    |> case do
      [t | _] ->
        lookup_autores_by_cedulas(autores, t[:autores] || [])

      _ ->
        {:error, :trabajo_no_encontrado}
    end
  end

  defp autores_for_trabajo(%{autores: autores, trabajos: trabajos}, key, :titulo) do
    trabajos
    |> Enum.filter(fn t -> t[:titulo] == key end)
    |> case do
      [t | _] ->
        lookup_autores_by_cedulas(autores, t[:autores] || [])

      _ ->
        {:error, :trabajo_no_encontrado}
    end
  end

  defp lookup_autores_by_cedulas(all_autores, cedulas) do
    all_autores
    |> Enum.filter(fn a -> Enum.member?(cedulas, a[:cedula]) end)
  end
end

# Para iniciar el servidor si el archivo se evalúa:
if __ENV__.file == Path.relative_to_cwd(__ENV__.file) do
  # No arrancamos automáticamente para evitar que se inicie en el cliente.
  # Llamar GradeServer.start() manualmente en el REPL del nodo servidor.
  :ok
end
