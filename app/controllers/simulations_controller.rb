# The switch for the simulation, on the home page.
class SimulationsController < ApplicationController
  def update
    simulation = Simulation.current
    if params[:enabled] == "1"
      simulation.switch_on
      redirect_to root_path, notice: "The simulation is on. It runs every hour, on the hour."
    else
      simulation.switch_off
      redirect_to root_path, notice: "The simulation is off, so nothing moves by itself."
    end
  end
end
